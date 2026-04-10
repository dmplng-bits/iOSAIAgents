//
//  FoundationModelsEngine.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import Foundation

// MARK: - Foundation Models Engine
//
// This file is compiled unconditionally on iOS 17+ but the type is decorated
// with @available(iOS 26, *) so the factory never instantiates it on earlier OS.
//
// PRODUCTION IMPLEMENTATION (when iOS 26 SDK is available):
// 1. Add `import FoundationModels` at the top of this file
// 2. Add the Foundation Models entitlement in Signing & Capabilities:
//    com.apple.developer.foundation-models.general-use
// 3. Replace `simulateModelResponse(for:)` call with:
//      let session = LanguageModelSession(instructions: systemPrompt)
//      let response = try await session.respond(to: command)
//      return parseResponse(response.content)
// 4. Delete the simulation helper and `simulateModelResponse(for:)` method.
//
// CURRENT BEHAVIOR:
// Runs a simulation that faithfully mimics the pipe-delimited response format
// defined in the system prompt. The surrounding parse/dispatch code is production-correct.

@available(iOS 26, *)
struct FoundationModelsEngine: AgentEngine {

    let modelName = "Apple Intelligence (Foundation Models)"

    // MARK: - System Prompt
    //
    // Instructs the model to return a strict pipe-delimited format.
    // This keeps max_tokens low (no prose) and makes parsing deterministic.

    private let systemPrompt = """
    You are a navigation assistant for a demo iOS app called AIAgentTestbed.

    The app has these navigation targets:
    - home: the main home screen
    - list: a list of items
    - detail: the detail screen for a named item (provide name in PARAM)
    - settings: app settings
    - filter: filter the list by a keyword (provide keyword in PARAM)
    - alert: show an alert with a message (provide message in PARAM)

    Parse the user's natural language command and respond with EXACTLY one line:
    ACTION|TARGET|PARAM

    Where:
    - ACTION: navigate | info | unknown
    - TARGET: home | list | detail | settings | filter | alert
    - PARAM: optional text (item name / filter keyword / alert message / info text)

    Examples:
    "go home"                  → navigate|home|
    "show the list"            → navigate|list|
    "open item Nike Air Max"   → navigate|detail|Nike Air Max
    "filter by red shoes"      → navigate|filter|red shoes
    "say hello world"          → navigate|alert|hello world
    "what can you do?"         → info||I can navigate to Home, List, Settings, filter items, or open item details.
    "purple monkey dishwasher" → unknown||Command not recognized. Try: go home, show list, filter shoes.

    Respond with ONLY the ACTION|TARGET|PARAM line. No explanations, no markdown.
    """

    // MARK: - Interpret

    func interpret(command: String) async throws -> EngineResult {
        // ─────────────────────────────────────────────────────────────
        // PRODUCTION: Uncomment when building with iOS 26 SDK
        // ─────────────────────────────────────────────────────────────
        // import FoundationModels   ← add at top of file
        //
        // let session = LanguageModelSession(instructions: systemPrompt)
        // let response = try await session.respond(to: command)
        // let action = parseResponse(response.content)
        // // NOTE: Foundation Models iOS 26 API does not expose token counts yet.
        // // tokenUsage remains nil; update to non-nil when Apple adds usage reporting.
        // return EngineResult(action: action, tokenUsage: nil, toolCallCount: 0)
        // ─────────────────────────────────────────────────────────────

        // SIMULATION: Mimics inference latency + pipe-delimited output format
        let latencyMs = Int.random(in: 150...400)
        try await Task.sleep(for: .milliseconds(latencyMs))

        let action = parseResponse(simulateModelResponse(for: command))
        // Foundation Models runs on-device via Apple's private stack.
        // Token counts are not exposed by the iOS 26 API as of this writing.
        return EngineResult(action: action, tokenUsage: nil, toolCallCount: 0)
    }

    // MARK: - Response Parser

    /// Parses the pipe-delimited format: `ACTION|TARGET|PARAM`
    /// This method is called identically in both simulation and production paths.
    private func parseResponse(_ response: String) -> AgentAction {
        let trimmed = response.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
            .map(String.init)

        guard parts.count >= 2 else {
            return .unknown("Foundation Models returned unexpected format: \(trimmed)")
        }

        let action = parts[0].lowercased().trimmingCharacters(in: .whitespaces)
        let target = parts[1].lowercased().trimmingCharacters(in: .whitespaces)
        let param  = parts.count >= 3 ? parts[2].trimmingCharacters(in: .whitespaces) : ""

        switch action {
        case "navigate":
            switch target {
            case "home":     return .navigate(.home)
            case "list":     return .navigate(.list)
            case "settings": return .navigate(.settings)
            case "detail":   return .navigate(.detail(param.isEmpty ? "Unknown Item" : param))
            case "filter":   return .navigate(.filter(param.isEmpty ? "" : param))
            case "alert":    return .navigate(.showAlert(param.isEmpty ? "Alert from Apple Intelligence" : param))
            default:         return .unknown("Foundation Models returned unknown target: \(target)")
            }

        case "info":
            return .showInfo(param.isEmpty ? target : param)

        case "unknown":
            return .unknown(param.isEmpty ? "Apple Intelligence could not parse the command." : param)

        default:
            return .unknown("Foundation Models returned unexpected action: \(action)")
        }
    }

    // MARK: - Simulation Helper (REMOVE in production)

    /// Simulates what Apple Intelligence would return in the pipe-delimited format.
    /// Delete this method entirely when replacing with `LanguageModelSession`.
    private func simulateModelResponse(for command: String) -> String {
        let lower = command.lowercased()

        if lower.contains("home") || lower.contains("main") || lower.contains("dashboard") {
            return "navigate|home|"
        }
        if lower.contains("setting") || lower.contains("config") || lower.contains("api") || lower.contains("prefer") {
            return "navigate|settings|"
        }
        if lower.contains("filter") || lower.contains("search") || lower.contains("find") {
            let stopWords: Set<String> = ["filter", "by", "search", "for", "find", "me", "the", "show"]
            let words = lower.components(separatedBy: .whitespaces).filter { !stopWords.contains($0) && !$0.isEmpty }
            let keyword = words.joined(separator: " ")
            return "navigate|filter|\(keyword.isEmpty ? "item" : keyword)"
        }
        if lower.contains("detail") || lower.contains("open item") || lower.contains("view item") || lower.contains("about") {
            let name = extractAfter(triggers: ["detail for", "detail of", "detail", "open item", "view item", "about"], in: lower)
            return "navigate|detail|\(name ?? "Item")"
        }
        if lower.contains("list") || lower.contains("item") || lower.contains("browse") || lower.contains("catalog") {
            return "navigate|list|"
        }
        if lower.contains("alert") || lower.contains("say") || lower.contains("notify") || lower.contains("tell") {
            let msg = extractAfter(triggers: ["alert", "say", "notify", "tell me"], in: lower)
            return "navigate|alert|\(msg ?? "Hello from Apple Intelligence")"
        }
        if lower.contains("what") || lower.contains("help") || lower.contains("can you") {
            return "info||I can navigate to Home, List, Settings, filter items by keyword, or open item details."
        }

        return "unknown||Apple Intelligence: command not recognized. Try 'go home', 'show the list', or 'filter by shoes'."
    }

    private func extractAfter(triggers: [String], in input: String) -> String? {
        for trigger in triggers {
            if let range = input.range(of: trigger) {
                let remainder = input[range.upperBound...]
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !remainder.isEmpty { return remainder }
            }
        }
        return nil
    }
}
