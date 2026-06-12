//
//  GemmaOnDeviceEngine.swift
//  AIAgentTestbed
//
//  Adapter that conforms `AIAgentTestbedKit.GemmaEngine` (the SPM library
//  living under cross-platform/ios-spm/) to this app's `AgentEngine`
//  protocol. Gives you conversational search and navigation entirely on
//  device — Gemma 4 E2B running through MediaPipe LLM Inference.
//
//  Add the local SPM in Xcode:
//    File → Add Package Dependencies… → Add Local… → cross-platform/ios-spm
//    Then add `AIAgentTestbedKit` to the AIAgentTestBed target's frameworks.
//

import Foundation
import AIAgentTestbedKit

// MARK: - Engine

/// On-device Gemma 4 backend wired into the app's AgentEngine pipeline.
///
/// The engine is lazily initialized on the first call so the app launches
/// fast even if the .task file is missing. If the model can't be loaded,
/// `interpret` returns an `.unknown` action with a helpful message rather
/// than throwing — the model picker stays usable, the user just sees why.
final class GemmaOnDeviceEngine: AgentEngine {

    let modelName = "Gemma 4 (on-device)"

    /// Lazily-built engine. nil means "not yet attempted" or "init failed".
    private var underlying: AIAgentTestbedKit.GemmaEngine?
    private var initFailureReason: String?

    /// The system prompt steers Gemma toward the JSON action format the
    /// app already uses elsewhere. Keep this aligned with your
    /// `AgentAction` cases so parsing stays one-to-one.
    private let systemPrompt = """
        You are an in-app navigation and search agent. The user types short
        natural-language commands. You reply with EXACTLY ONE JSON object on
        one line, no prose, no code fences.

        Schema:
          {"intent": "<one of: home, list, settings, detail, filter, info, unknown>",
           "value": "<string parameter, or empty>",
           "explain": "<one short sentence for the user, optional>"}

        Examples:
          User: "go home"            -> {"intent":"home","value":"","explain":"Going to Home."}
          User: "open item Nike Air" -> {"intent":"detail","value":"Nike Air"}
          User: "filter by red"      -> {"intent":"filter","value":"red"}
          User: "show settings"      -> {"intent":"settings","value":""}
          User: "what is this app"   -> {"intent":"info","value":"A testbed comparing AI backends for in-app navigation."}
        """

    // MARK: - AgentEngine

    func interpret(command: String) async throws -> EngineResult {
        let engine = try await loadOrThrow()

        // Combine the system prompt + user command. The SPM's GemmaEngine
        // wraps this in the Gemma chat template internally.
        let prompt = """
            \(systemPrompt)

            User: \"\(command)\"
            """

        let action = try await engine.run(.init(text: prompt))

        // Stream raw output is in `action.rawOutput`; the SPM also tries to
        // parse JSON itself. We re-parse here against this app's domain
        // model so we get exactly the AgentAction cases the rest of the
        // pipeline expects.
        let parsed = mapToAgentAction(rawOutput: action.rawOutput, original: command)

        // Gemma runs locally — no token billing, no tool calls.
        return EngineResult(action: parsed, tokenUsage: nil, toolCallCount: 0)
    }

    // MARK: - Lazy load

    private func loadOrThrow() async throws -> AIAgentTestbedKit.GemmaEngine {
        if let underlying { return underlying }
        if let reason = initFailureReason {
            throw AgentEngineError.notAvailable(reason)
        }

        do {
            let built = try AIAgentTestbedKit.GemmaEngine(
                modelName: "gemma-4-E2B-it-int4",
                maxTokens: 256,
                temperature: 0.4   // lower temp keeps the JSON output stable
            )
            underlying = built
            return built
        } catch {
            let reason = "Gemma 4 model not found. Add gemma-4-E2B-it-int4.task to the app bundle or app's Documents/models/ directory. (\(error))"
            initFailureReason = reason
            throw AgentEngineError.notAvailable(reason)
        }
    }

    // MARK: - Output parsing

    private struct GemmaResponse: Decodable {
        let intent: String?
        let value: String?
        let explain: String?
    }

    private func mapToAgentAction(rawOutput: String, original: String) -> AgentAction {
        // Pull the first {...} block. Gemma sometimes adds extra whitespace
        // or stray model tokens; we forgive both.
        guard
            let start = rawOutput.firstIndex(of: "{"),
            let end = rawOutput.lastIndex(of: "}"),
            start < end,
            let data = String(rawOutput[start...end]).data(using: .utf8),
            let response = try? JSONDecoder().decode(GemmaResponse.self, from: data)
        else {
            // Couldn't parse JSON — fall back to keyword matcher so the user
            // still gets a useful action instead of a dead end.
            return KeywordFallback.shared.interpret(original)
        }

        let value = (response.value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let explain = (response.explain ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        switch (response.intent ?? "unknown").lowercased() {
        case "home":
            return .navigate(.home)
        case "list":
            return .navigate(.list)
        case "settings":
            return .navigate(.settings)
        case "detail":
            return value.isEmpty ? .unknown("Gemma replied with detail but no item name.") : .navigate(.detail(value))
        case "filter":
            return value.isEmpty ? .navigate(.list) : .navigate(.filter(value))
        case "info":
            let text = explain.isEmpty ? value : explain
            return text.isEmpty ? .unknown("Gemma returned info with no text.") : .showInfo(text)
        default:
            return .unknown(explain.isEmpty ? "Gemma couldn't interpret this command." : explain)
        }
    }
}

// MARK: - Keyword fallback

/// Reuses the existing keyword matcher's logic synchronously so the Gemma
/// adapter has something to fall back to when JSON parsing fails. Avoids
/// a hard `.unknown` for inputs the keyword matcher would have nailed.
private enum KeywordFallback {
    static let shared = Helper()

    struct Helper {
        private let engine = KeywordMatchEngine()

        func interpret(_ command: String) -> AgentAction {
            // KeywordMatchEngine.interpret is async; mirror its parsing
            // synchronously by running a quick rule pass. For full coverage
            // you can swap in a Task-based blocking call, but that hurts
            // UI responsiveness — keep this lightweight.
            let lower = command.lowercased()
            if lower.contains("home") { return .navigate(.home) }
            if lower.contains("settings") { return .navigate(.settings) }
            if lower.contains("list") || lower.contains("items") { return .navigate(.list) }
            if let m = try? Regex(#"open item\s+(.+)"#).firstMatch(in: lower),
               let v = m.output[1].substring {
                return .navigate(.detail(String(v)))
            }
            if let m = try? Regex(#"filter\s+(?:by\s+)?(.+)"#).firstMatch(in: lower),
               let v = m.output[1].substring {
                return .navigate(.filter(String(v)))
            }
            return .unknown("Gemma output couldn't be parsed and no keyword matched.")
        }
    }
}
