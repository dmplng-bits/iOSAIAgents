//
//  ClaudeAPIEngine.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import Foundation

/// Calls Anthropic's Messages API via URLSession. No SDK dependencies — plain REST.
///
/// System prompt instructs Claude to return compact JSON so `max_tokens: 100`
/// is sufficient and cost is minimal (< $0.001 per command at Haiku pricing).
struct ClaudeAPIEngine: AgentEngine {

    let modelName = "Claude API (claude-haiku-4-5)"

    private let apiKey: String
    private let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    // MARK: - System Prompt

    private let systemPrompt = """
    You are a navigation assistant for a demo iOS app called AIAgentTestbed.

    Parse the user's command and respond with ONLY a JSON object — no markdown, no explanation.

    JSON schema:
    {
      "action": "navigate" | "info" | "unknown",
      "target": "home" | "list" | "detail" | "settings" | "filter" | "alert",
      "param": "<string, optional>"
    }

    Rules:
    - "action" is always present
    - "target" is required when action is "navigate"
    - "param" carries the item name for "detail", keyword for "filter", message for "alert"
    - For "info", put the informational text in "param" and omit "target"
    - For "unknown", explain briefly in "param"

    Examples:
    User: go home             → {"action":"navigate","target":"home"}
    User: show me the list    → {"action":"navigate","target":"list"}
    User: open item Nike Air  → {"action":"navigate","target":"detail","param":"Nike Air"}
    User: filter by red shoes → {"action":"navigate","target":"filter","param":"red shoes"}
    User: say hello           → {"action":"navigate","target":"alert","param":"hello"}
    User: what can you do?    → {"action":"info","param":"I can navigate to home, list, detail, settings, or filter items."}
    User: xyzzy               → {"action":"unknown","param":"Command not recognized. Try: go home, show list, filter shoes."}
    """

    // MARK: - Init

    init(apiKey: String) {
        self.apiKey = apiKey
    }

    // MARK: - Interpret

    func interpret(command: String) async throws -> EngineResult {
        guard !apiKey.isEmpty else {
            throw AgentEngineError.apiKeyMissing
        }

        let requestBody = ClaudeRequest(
            model: "claude-haiku-4-5-20251001",
            maxTokens: 100,
            system: systemPrompt,
            messages: [ClaudeMessage(role: "user", content: command)]
        )

        let bodyData = try JSONEncoder().encode(requestBody)

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.httpBody = bodyData
        request.timeoutInterval = 15

        let start = Date()
        let (data, response) = try await URLSession.shared.data(for: request)
        let latencyMs = Int(Date().timeIntervalSince(start) * 1000)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AgentEngineError.networkError("Non-HTTP response")
        }

        // Log request metadata BEFORE parsing, so we capture the round-trip even
        // if the response body is malformed. No body content is ever stored — only sizes.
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
            if let errorBody = try? JSONDecoder().decode(ClaudeErrorResponse.self, from: data) {
                throw AgentEngineError.networkError("API error \(httpResponse.statusCode): \(errorBody.error.message)")
            }
            throw AgentEngineError.networkError("HTTP \(httpResponse.statusCode)")
        }

        let claudeResponse = try JSONDecoder().decode(ClaudeResponse.self, from: data)

        guard let content = claudeResponse.content.first?.text else {
            throw AgentEngineError.invalidResponse("Empty content array in response")
        }

        // Extract real token counts from the API response.
        // The Anthropic API always includes a `usage` object — we map it directly
        // to TokenUsage so RateLimiter can calculate the actual call cost.
        let tokenUsage = TokenUsage(
            inputTokens:  claudeResponse.usage.inputTokens,
            outputTokens: claudeResponse.usage.outputTokens
        )

        return EngineResult(
            action:        parseJSON(content),
            tokenUsage:    tokenUsage,
            toolCallCount: 0
        )
    }

    // MARK: - JSON Parsing

    private func parseJSON(_ rawText: String) -> AgentAction {
        // Strip markdown code fences defensively (Claude occasionally wraps JSON)
        let stripped = rawText
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let data = stripped.data(using: .utf8),
              let parsed = try? JSONDecoder().decode(ClaudeActionResponse.self, from: data) else {
            return .unknown("Claude returned non-JSON: \(rawText.prefix(100))")
        }

        switch parsed.action {
        case "navigate":
            switch parsed.target ?? "" {
            case "home":     return .navigate(.home)
            case "list":     return .navigate(.list)
            case "settings": return .navigate(.settings)
            case "detail":   return .navigate(.detail(parsed.param ?? "Unknown Item"))
            case "filter":   return .navigate(.filter(parsed.param ?? ""))
            case "alert":    return .navigate(.showAlert(parsed.param ?? "Alert from Claude"))
            default:         return .unknown("Claude returned unknown target: \(parsed.target ?? "nil")")
            }

        case "info":
            return .showInfo(parsed.param ?? "")

        case "unknown":
            return .unknown(parsed.param ?? "Claude could not parse the command.")

        default:
            return .unknown("Claude returned unexpected action: \(parsed.action)")
        }
    }
}

// MARK: - Codable Models (private to this file)

private struct ClaudeRequest: Encodable {
    let model: String
    let maxTokens: Int
    let system: String
    let messages: [ClaudeMessage]

    enum CodingKeys: String, CodingKey {
        case model, system, messages
        case maxTokens = "max_tokens"
    }
}

private struct ClaudeMessage: Encodable {
    let role: String
    let content: String
}

private struct ClaudeResponse: Decodable {
    let content: [ClaudeContentBlock]
    let usage: ClaudeUsage
}

/// The `usage` object Anthropic includes in every response.
/// Maps directly to our `TokenUsage` struct for cost calculation.
private struct ClaudeUsage: Decodable {
    let inputTokens: Int
    let outputTokens: Int

    enum CodingKeys: String, CodingKey {
        case inputTokens  = "input_tokens"
        case outputTokens = "output_tokens"
    }
}

private struct ClaudeContentBlock: Decodable {
    let type: String
    let text: String
}

private struct ClaudeErrorResponse: Decodable {
    let error: ClaudeError
    struct ClaudeError: Decodable {
        let message: String
    }
}

private struct ClaudeActionResponse: Decodable {
    let action: String
    let target: String?
    let param: String?
}
