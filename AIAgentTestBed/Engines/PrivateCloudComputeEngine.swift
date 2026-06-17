//
//  PrivateCloudComputeEngine.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-06-17.
//

import Foundation
import FoundationModels

// MARK: - Private Cloud Compute Engine
//
// Apple's server-side model, reached over Private Cloud Compute (WWDC26).
// Compared to the on-device Foundation Models engine it offers a larger 32K
// context window and stronger reasoning, while staying end-to-end private:
//   • No API key, OAuth, or account setup — auth is handled by the platform.
//   • Free to use, so token counts are reported for transparency but never
//     priced (see AIModelOption.incursCloudCost).
//   • Backed by `PrivateCloudComputeLanguageModel` through the same
//     `LanguageModelSession` surface as the on-device model, so the parsing and
//     dispatch code is identical to FoundationModelsEngine.
//
// The token-usage and PCC APIs ship in the iOS 26.4 SDK, hence @available below.

@available(iOS 26.4, *)
struct PrivateCloudComputeEngine: AgentEngine {

    let modelName = "Apple Intelligence (Private Cloud Compute)"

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
    """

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
        // A LanguageModelSession backed by the Private Cloud Compute model.
        // Reasoning level can be tuned per request via ContextOptions; the
        // default is a good fit for short navigation commands.
        let session = LanguageModelSession(
            model: PrivateCloudComputeLanguageModel(),
            instructions: instructions
        )

        do {
            let response = try await session.respond(
                to: command,
                generating: ParsedCommand.self
            )

            let action = mapAction(from: response.content)
            let usage  = tokenUsage(from: response)
            return EngineResult(action: action, tokenUsage: usage, toolCallCount: 0)

        } catch {
            return EngineResult(
                action: .unknown("Private Cloud Compute could not handle that command: \(error.localizedDescription)"),
                tokenUsage: nil,
                toolCallCount: 0
            )
        }
    }

    // MARK: - Mapping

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
            case "alert":    return .navigate(.showAlert(param.isEmpty ? "Alert from Private Cloud Compute" : param))
            default:         return .unknown("Private Cloud Compute returned an unknown target: \(target)")
            }

        case "info":
            return .showInfo(param.isEmpty ? "I can navigate to Home, List, Settings, filter items, or open item details." : param)

        case "unknown":
            return .unknown(param.isEmpty ? "Private Cloud Compute could not parse the command." : param)

        default:
            return .unknown("Private Cloud Compute returned an unexpected action: \(action)")
        }
    }

    // MARK: - Token Usage

    private func tokenUsage(from response: LanguageModelSession.Response<ParsedCommand>) -> TokenUsage? {
        let usage = response.usage
        return TokenUsage(
            inputTokens:           usage.input.totalTokenCount,
            outputTokens:          usage.output.totalTokenCount,
            cachedInputTokens:     usage.input.cachedTokenCount,
            reasoningOutputTokens: usage.output.reasoningTokenCount
        )
    }
}
