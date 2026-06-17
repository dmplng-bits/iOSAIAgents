//
//  AgentEngine.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import Foundation

// MARK: - EngineResult

/// The value returned by every engine's `interpret` call.
/// Bundles the navigation action with optional metadata that callers use
/// for cost tracking, logging, and transparency features.
///
/// Why a struct instead of a tuple?
///   Structs are named — `result.tokenUsage` is clearer than `result.1`.
///   They also conform to `Sendable` automatically when all fields do,
///   so EngineResult is safe to pass across actor boundaries.
struct EngineResult: Sendable {
    /// The parsed navigation or information action.
    let action: AgentAction

    /// Token consumption reported by the engine.
    /// `nil` for engines with no token concept (Keyword, CoreML).
    /// Non-nil for ClaudeAPIEngine (extracted from response.usage),
    /// ReActEngine (accumulated across all tool-call iterations), and — as of
    /// WWDC26 — FoundationModelsEngine, which now reports input/output token
    /// counts (plus cached and reasoning tokens) via `response.usage`. Those
    /// on-device tokens are free, so they show in the activity log but are kept
    /// out of the cloud cost estimator.
    let tokenUsage: TokenUsage?

    /// How many tool calls were made during this result.
    /// 0 for all single-shot engines; ≥1 for ReActEngine when tools were invoked.
    /// Shown in ActivityLogView so users can see the depth of a ReAct reasoning chain.
    let toolCallCount: Int
}

// MARK: - Protocol

/// The single abstraction all AI backends conform to.
/// `interpret` is `async throws` so network calls, Core ML inference,
/// and on-device LLMs all fit naturally without wrapper overhead.
protocol AgentEngine: Sendable {
    var modelName: String { get }
    func interpret(command: String) async throws -> EngineResult
}

// MARK: - Engine Errors

enum AgentEngineError: LocalizedError {
    case notAvailable(String)
    case invalidResponse(String)
    case networkError(String)
    case apiKeyMissing

    /// Thrown by ReActEngine when a tool needs consent that hasn't been asked yet.
    /// AgentViewModel catches this and sets `pendingConsentCategory`, which triggers
    /// ConsentGateView. If the user grants consent, the command can be retried.
    case consentRequired(ToolCategory)

    /// Thrown by ReActEngine when a tool's category has been explicitly denied.
    /// No ConsentGateView is shown — the user already decided. AgentViewModel
    /// surfaces this as a plain informational alert.
    case consentDenied(ToolCategory)

    /// Thrown by ReActEngine when the tool-call loop exceeds `maxIterations`.
    /// Prevents runaway API costs from infinite reasoning chains.
    case maxIterationsReached(Int)

    var errorDescription: String? {
        switch self {
        case .notAvailable(let reason):
            return "Engine unavailable: \(reason)"
        case .invalidResponse(let detail):
            return "Invalid response: \(detail)"
        case .networkError(let detail):
            return "Network error: \(detail)"
        case .apiKeyMissing:
            return "Claude API key is not configured."
        case .consentRequired(let category):
            return "The agent needs permission to use \(category.rawValue) before it can proceed."
        case .consentDenied(let category):
            return "\(category.rawValue) access was denied. You can reset this in Settings → Privacy → Tool Consent."
        case .maxIterationsReached(let limit):
            return "The agent exceeded \(limit) reasoning steps without completing the task."
        }
    }
}

// MARK: - Factory

/// Creates the appropriate engine for the selected model.
/// If Foundation Models is requested on iOS < 26, falls back silently to Keyword engine.
/// The AgentViewModel already shows a toast explaining the fallback to the user.
enum AgentEngineFactory {

    @MainActor
    static func makeEngine(
        for option: AIModelOption,
        apiKey: String,
        consentManager: ConsentManager
    ) -> any AgentEngine {
        switch option {
        case .keyword:
            return KeywordMatchEngine()

        case .coreML:
            return CoreMLEngine()

        case .foundationModels:
            if #available(iOS 26, *) {
                return FoundationModelsEngine()
            } else {
                return KeywordMatchEngine()
            }

        case .privateCloudCompute:
            // Apple's server model over Private Cloud Compute. Needs the 26.4
            // SDK/runtime; falls back to Keyword on older OS, same as above.
            if #available(iOS 26.4, *) {
                return PrivateCloudComputeEngine()
            } else {
                return KeywordMatchEngine()
            }

        case .gemmaOnDevice:
            // Conversational on-device LLM via the AIAgentTestbedKit SPM.
            // Initialization is lazy; if the .task bundle isn't present
            // the engine surfaces a `.notAvailable` error and the existing
            // alert pipeline tells the user how to fix it.
            return GemmaOnDeviceEngine()

        case .claudeAPI:
            return ClaudeAPIEngine(apiKey: apiKey)

        case .reactAgent:
            return ReActEngine(apiKey: apiKey, consentManager: consentManager)
        }
    }
}
