//
//  FoundationModelsEngine.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import Foundation
import FoundationModels

// MARK: - Foundation Models Engine
//
// On-device Apple Intelligence backend. Gated to iOS 26+ via @available so the
// factory never instantiates it on earlier OS.
//
// As of WWDC26 (iOS 26.4 SDK) this is a real implementation, not a simulation:
//   • Drives `LanguageModelSession` against the on-device system model.
//   • Uses `@Generable` structured output instead of parsing a hand-rolled,
//     pipe-delimited string — the model fills in a typed `ParsedCommand`, which
//     removes a whole class of formatting/parse bugs.
//   • Reports token usage from `response.usage` (input/output, plus cached and
//     reasoning tokens). These tokens are free — the model runs on device — so
//     they surface in the activity log but stay out of the cloud cost estimator.
//
// Requires the Foundation Models entitlement in Signing & Capabilities:
//   com.apple.developer.foundation-models.general-use

@available(iOS 26, *)
struct FoundationModelsEngine: AgentEngine {

    let modelName = "Apple Intelligence (Foundation Models)"

    // MARK: - Instructions
    //
    // With structured generation the model no longer formats a string; it fills
    // a `ParsedCommand`. The instructions describe what each field means.

    private let instructions = """
    You are a navigation assistant for a demo iOS app called AIAgentTestbed.

    The app has these navigation targets:
    - home: the main home screen
    - list: a list of items
    - detail: the detail screen for a named item (put the item name in `param`)
    - settings: app settings
    - filter: filter the list by a keyword (put the keyword in `param`)
    - alert: show an alert with a message (put the message in `param`)

    Parse the user's natural language command into the requested fields.

    `action` rules:
    - "navigate" when the user wants to go to a target or perform an app action.
    - "info" when the user is asking what the app can do; put the answer in `param`
      and leave `target` empty.
    - "unknown" when the command can't be understood; briefly explain in `param`
      and leave `target` empty.

    Examples:
    "go home"                  → action=navigate, target=home,     param=
    "show the list"            → action=navigate, target=list,     param=
    "open item Nike Air Max"   → action=navigate, target=detail,   param=Nike Air Max
    "filter by red shoes"      → action=navigate, target=filter,   param=red shoes
    "say hello world"          → action=navigate, target=alert,    param=hello world
    "what can you do?"         → action=info,     target=,         param=I can navigate to Home, List, Settings, filter items, or open item details.
    "purple monkey dishwasher" → action=unknown,  target=,         param=Command not recognized. Try: go home, show list, filter shoes.
    """

    // MARK: - Structured Output
    //
    // The model populates this directly. `@Guide` constrains/explains each field.

    @Generable
    struct ParsedCommand {
        @Guide(description: "One of: navigate, info, unknown")
        var action: String

        @Guide(description: "One of: home, list, detail, settings, filter, alert. Empty when action is info or unknown.")
        var target: String

        @Guide(description: "Item name for detail, keyword for filter, message for alert, the answer text for info, or the reason for unknown. May be empty.")
        var param: String
    }

    // MARK: - Interpret

    func interpret(command: String) async throws -> EngineResult {
        let session = LanguageModelSession(instructions: instructions)

        do {
            let response = try await session.respond(
                to: command,
                generating: ParsedCommand.self
            )

            let action = mapAction(from: response.content)
            let usage  = tokenUsage(from: response)
            return EngineResult(action: action, tokenUsage: usage, toolCallCount: 0)

        } catch {
            // Guardrail rejections, context-window overflow, etc. surface as a
            // friendly unknown rather than crashing the console.
            return EngineResult(
                action: .unknown("Apple Intelligence could not handle that command: \(error.localizedDescription)"),
                tokenUsage: nil,
                toolCallCount: 0
            )
        }
    }

    // MARK: - Mapping

    /// Maps the model's structured output onto the app's `AgentAction`.
    private func mapAction(from parsed: ParsedCommand) -> AgentAction {
        let action = parsed.action.lowercased().trimmingCharacters(in: .whitespaces)
        let target = parsed.target.lowercased().trimmingCharacters(in: .whitespaces)
        let param  = parsed.param.trimmingCharacters(in: .whitespacesAndNewlines)

        switch action {
        case "navigate":
            switch target {
            case "home":     return .navigate(.home)
            case "list":     return .navigate(.list)
            case "settings": return .navigate(.settings)
            case "detail":   return .navigate(.detail(param.isEmpty ? "Unknown Item" : param))
            case "filter":   return .navigate(.filter(param))
            case "alert":    return .navigate(.showAlert(param.isEmpty ? "Alert from Apple Intelligence" : param))
            default:         return .unknown("Foundation Models returned an unknown target: \(target)")
            }

        case "info":
            return .showInfo(param.isEmpty ? "I can navigate to Home, List, Settings, filter items, or open item details." : param)

        case "unknown":
            return .unknown(param.isEmpty ? "Apple Intelligence could not parse the command." : param)

        default:
            return .unknown("Foundation Models returned an unexpected action: \(action)")
        }
    }

    // MARK: - Token Usage
    //
    // `response.usage` ships in the iOS 26.4 SDK. Older runtimes simply report
    // no usage (nil), and the rest of the pipeline already treats nil as "free".

    private func tokenUsage(from response: LanguageModelSession.Response<ParsedCommand>) -> TokenUsage? {
        guard #available(iOS 26.4, *) else { return nil }
        let usage = response.usage
        return TokenUsage(
            inputTokens:           usage.input.totalTokenCount,
            outputTokens:          usage.output.totalTokenCount,
            cachedInputTokens:     usage.input.cachedTokenCount,
            reasoningOutputTokens: usage.output.reasoningTokenCount
        )
    }
}
