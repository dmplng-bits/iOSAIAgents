//
//  ReActEngine.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import Foundation

// MARK: - ReActEngine

/// The fifth engine option: a tool-calling agent using the ReAct (Reason + Act) pattern.
///
/// **How ReAct works:**
///   1. Send the user command to Claude along with tool definitions.
///   2. Claude thinks, then either responds with a final answer OR calls a tool.
///   3. If a tool is called: execute it, send the result back to Claude as a `tool_result`.
///   4. Claude receives the tool result and reasons again (back to step 2).
///   5. Repeat until Claude returns `stop_reason == "end_turn"` (no more tools needed).
///   6. Parse Claude's final text as an AgentAction JSON and return.
///
/// **Cost transparency:** Each loop iteration is one full Claude API call.
///   `toolCallCount` in `EngineResult` records how many tool calls happened.
///   `tokenUsage` accumulates across all iterations so the cost estimate is accurate.
///
/// **Safety:** Consent is checked per-tool before `execute` is called.
///   If a tool hasn't been consented to, the engine throws `consentRequired` and
///   the loop stops — no tool is ever run before the user approves.
struct ReActEngine: AgentEngine {

    let modelName = "ReAct Agent (Claude + Tools)"

    private let apiKey: String
    private let consentManager: ConsentManager
    private let maxIterations = 10
    private let tools: [any AgentTool]
    private let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    // System prompt instructs Claude to use tools when needed, then return final JSON.
    private let systemPrompt = """
    You are a navigation and information assistant for a demo iOS app called AIAgentTestbed.

    Use your tools when the task requires real data, app navigation, or automations.
    Call as many tools as needed — each result will be returned so you can reason further.

    When you have finished all reasoning and tool calls, respond with ONLY this JSON object
    — no markdown, no explanation, no trailing text:
    {"action":"navigate"|"info"|"unknown","target":"home"|"list"|"detail"|"settings"|"filter"|"alert","param":"<string, optional>"}

    Rules:
    - "action" is always required
    - "target" is required when action is "navigate"
    - "param" carries item name for "detail", keyword for "filter", message for "alert"
    - For "info" put the answer in "param" and omit "target"
    - For "unknown" briefly explain why in "param"
    """

    // MARK: - Init

    init(apiKey: String, consentManager: ConsentManager) {
        self.apiKey = apiKey
        self.consentManager = consentManager
        self.tools = [WebFetchTool(), NavigationTool(), ShortcutRunnerTool()]
    }

    // MARK: - Interpret (ReAct Loop)

    func interpret(command: String) async throws -> EngineResult {
        guard !apiKey.isEmpty else { throw AgentEngineError.apiKeyMissing }

        // Build the tool definitions array to send to Claude.
        let toolDefs = tools.map {
            ToolDefinition(name: $0.name, description: $0.description, inputSchema: $0.inputSchema)
        }

        // The message history grows with each iteration:
        //   user → assistant (tool_use) → user (tool_result) → assistant (tool_use) → ...
        var messages: [[String: Any]] = [
            ["role": "user", "content": command]
        ]

        var totalInputTokens  = 0
        var totalOutputTokens = 0
        var toolCallCount     = 0

        for _ in 0..<maxIterations {

            // ── Step A: Call Claude ────────────────────────────────────────────
            let response = try await callClaude(messages: messages, toolDefs: toolDefs)
            totalInputTokens  += response.inputTokens
            totalOutputTokens += response.outputTokens

            switch response.stopReason {

            // ── Step B: Claude wants to call tools ────────────────────────────
            case "tool_use":

                // Echo the assistant message back in the next request.
                // Claude requires that its previous content blocks appear verbatim.
                let assistantContent: [[String: Any]] = response.blocks.map { block in
                    switch block {
                    case .text(let text):
                        return ["type": "text", "text": text]
                    case .toolUse(let id, let name, let inputJSON):
                        // Re-parse the JSON string back to an object for the request body.
                        let inputData = Data(inputJSON.utf8)
                        let inputObj  = (try? JSONSerialization.jsonObject(with: inputData)) ?? [String: Any]()
                        return ["type": "tool_use", "id": id, "name": name, "input": inputObj]
                    }
                }
                messages.append(["role": "assistant", "content": assistantContent])

                // Execute each tool call and collect results.
                var toolResults: [[String: Any]] = []
                for block in response.blocks {
                    guard case .toolUse(let id, let name, let inputJSON) = block else { continue }

                    // Find the matching tool implementation.
                    guard let tool = tools.first(where: { $0.name == name }) else {
                        toolResults.append([
                            "type": "tool_result", "tool_use_id": id,
                            "content": "Error: unknown tool '\(name)'"
                        ])
                        continue
                    }

                    // ── Consent gate ──────────────────────────────────────────
                    // Check on @MainActor — ConsentManager is isolated there.
                    // We hop with await MainActor.run so no thread-safety issue.
                    if let category = tool.requiredConsent {
                        let status = await MainActor.run { consentManager.status(for: category) }
                        switch status {
                        case .notAsked: throw AgentEngineError.consentRequired(category)
                        case .denied:   throw AgentEngineError.consentDenied(category)
                        case .granted:  break
                        }
                    }

                    // Execute and capture the result (or a user-friendly error).
                    toolCallCount += 1
                    let result: String
                    do {
                        result = try await tool.execute(inputJSON: inputJSON)
                    } catch {
                        result = "Tool '\(name)' error: \(error.localizedDescription)"
                    }

                    toolResults.append([
                        "type": "tool_result", "tool_use_id": id, "content": result
                    ])
                }

                // Append the tool results as a user message for the next iteration.
                messages.append(["role": "user", "content": toolResults])

            // ── Step C: Claude is done — parse final answer ───────────────────
            case "end_turn":
                // Concatenate all text blocks in the final response.
                let finalText = response.blocks.compactMap { block -> String? in
                    guard case .text(let t) = block else { return nil }
                    return t
                }.joined(separator: "\n")

                return EngineResult(
                    action:        parseAction(finalText),
                    tokenUsage:    TokenUsage(inputTokens: totalInputTokens, outputTokens: totalOutputTokens),
                    toolCallCount: toolCallCount
                )

            default:
                // Unexpected stop_reason — exit the loop and fall through to maxIterations error.
                break
            }
        }

        throw AgentEngineError.maxIterationsReached(maxIterations)
    }

    // MARK: - Single Claude API Call

    /// Sends one request to the Anthropic Messages API and returns the parsed response.
    /// Called once per loop iteration in `interpret`.
    private func callClaude(messages: [[String: Any]], toolDefs: [ToolDefinition]) async throws -> ParsedResponse {

        // Encode tool definitions via Codable, then convert to `Any` so they
        // can be embedded in the [String: Any] body dictionary.
        let toolsData  = try JSONEncoder().encode(toolDefs)
        let toolsArray = (try? JSONSerialization.jsonObject(with: toolsData)) ?? [Any]()

        let body: [String: Any] = [
            "model":      "claude-haiku-4-5-20251001",
            "max_tokens": 1024,
            "system":     systemPrompt,
            "tools":      toolsArray,
            "messages":   messages
        ]

        let bodyData = try JSONSerialization.data(withJSONObject: body)

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey,              forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01",        forHTTPHeaderField: "anthropic-version")
        request.httpBody = bodyData
        request.timeoutInterval = 30  // ReAct calls can take longer (tool execution + reasoning)

        let start = Date()
        let (data, response) = try await URLSession.shared.data(for: request)
        let latencyMs = Int(Date().timeIntervalSince(start) * 1000)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AgentEngineError.networkError("Non-HTTP response")
        }

        // Log the network metadata — no body content, just sizes and status.
        await NetworkLogger.shared?.log(NetworkLogEntry(
            id:                UUID(),
            timestamp:         Date(),
            method:            "POST",
            host:              endpoint.host ?? "api.anthropic.com",
            path:              endpoint.path,
            requestBodyBytes:  bodyData.count,
            responseBodyBytes: data.count,
            statusCode:        httpResponse.statusCode,
            latencyMs:         latencyMs,
            engineName:        modelName
        ))

        guard httpResponse.statusCode == 200 else {
            let msg = (try? JSONDecoder().decode(ReactErrorBody.self, from: data))?.error.message
                   ?? "HTTP \(httpResponse.statusCode)"
            throw AgentEngineError.networkError("API error \(httpResponse.statusCode): \(msg)")
        }

        return try parseResponse(data)
    }

    // MARK: - Response Parsing

    /// Parses the raw JSON bytes from the Anthropic API into a typed `ParsedResponse`.
    /// Uses `JSONSerialization` rather than `Decodable` because the `input` field in
    /// `tool_use` blocks is an arbitrary JSON object — not a typed struct we can declare.
    private func parseResponse(_ data: Data) throws -> ParsedResponse {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AgentEngineError.invalidResponse("Non-JSON response from Claude")
        }

        let stopReason  = json["stop_reason"] as? String ?? "unknown"
        let rawContent  = json["content"]     as? [[String: Any]] ?? []

        var blocks: [ParsedBlock] = []
        for blockDict in rawContent {
            let type = blockDict["type"] as? String ?? ""
            switch type {
            case "text":
                if let text = blockDict["text"] as? String, !text.isEmpty {
                    blocks.append(.text(text))
                }
            case "tool_use":
                let id       = blockDict["id"]   as? String ?? ""
                let name     = blockDict["name"]  as? String ?? ""
                let inputObj = blockDict["input"] as? [String: Any] ?? [:]
                // Serialize the input dict back to a JSON string for AgentTool.execute(inputJSON:).
                let inputData = (try? JSONSerialization.data(withJSONObject: inputObj)) ?? Data()
                let inputJSON = String(data: inputData, encoding: .utf8) ?? "{}"
                blocks.append(.toolUse(id: id, name: name, inputJSON: inputJSON))
            default:
                break  // ignore unknown block types
            }
        }

        let usage = json["usage"] as? [String: Any] ?? [:]
        return ParsedResponse(
            stopReason:    stopReason,
            blocks:        blocks,
            inputTokens:   usage["input_tokens"]  as? Int ?? 0,
            outputTokens:  usage["output_tokens"] as? Int ?? 0
        )
    }

    // MARK: - Final Action Parsing

    /// Parses Claude's final text response into an `AgentAction`.
    /// The format is identical to `ClaudeAPIEngine` — Claude is instructed by the
    /// system prompt to output the same compact JSON schema.
    private func parseAction(_ rawText: String) -> AgentAction {
        let stripped = rawText
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```",     with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        struct ActionJSON: Decodable {
            let action: String
            let target: String?
            let param:  String?
        }

        guard let data   = stripped.data(using: .utf8),
              let parsed = try? JSONDecoder().decode(ActionJSON.self, from: data) else {
            // If no JSON was returned, treat the final text as an informational answer.
            return .showInfo(stripped.isEmpty ? "ReAct agent completed with no response." : stripped)
        }

        switch parsed.action {
        case "navigate":
            switch parsed.target ?? "" {
            case "home":     return .navigate(.home)
            case "list":     return .navigate(.list)
            case "settings": return .navigate(.settings)
            case "detail":   return .navigate(.detail(parsed.param ?? "Unknown Item"))
            case "filter":   return .navigate(.filter(parsed.param ?? ""))
            case "alert":    return .navigate(.showAlert(parsed.param ?? "Alert from ReAct"))
            default:         return .unknown("ReAct returned unknown target: \(parsed.target ?? "nil")")
            }
        case "info":    return .showInfo(parsed.param ?? "")
        case "unknown": return .unknown(parsed.param ?? "ReAct agent could not complete the task.")
        default:        return .unknown("ReAct returned unexpected action: \(parsed.action)")
        }
    }
}

// MARK: - Private Types

/// A parsed content block from Claude's response.
private enum ParsedBlock {
    case text(String)
    case toolUse(id: String, name: String, inputJSON: String)
}

/// The result of one Claude API call within the ReAct loop.
private struct ParsedResponse {
    let stopReason:   String
    let blocks:       [ParsedBlock]
    let inputTokens:  Int
    let outputTokens: Int
}

/// Minimal Decodable for the Anthropic API error body.
private struct ReactErrorBody: Decodable {
    let error: ErrorDetail
    struct ErrorDetail: Decodable { let message: String }
}
