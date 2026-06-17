// RateLimiter.swift
// AIAgentTestbed
// Created by Preet Singh on 2026-03-01
//
// Tracks API usage within a session and enforces a user-configured call limit.
//
// Key design decisions:
//   Session-scoped: counters reset every time the app moves to foreground.
//     This is simpler than persisting daily counts and avoids needing a persistent store.
//     For a learning/testbed app this is the right trade-off.
//
//   Three-state result: .allowed / .warning / .blocked
//     Warning fires when ≤5 calls remain. This gives the user a chance to stop
//     voluntarily before hitting the hard limit.
//
//   Cloud-only rate limiting: on-device engines (Keyword, CoreML, FoundationModels)
//     have zero network cost. The hard limit only applies to cloud engine calls.
//     All calls are counted for the informational badge regardless.
//
//   Token-based cost estimation: when engines return TokenUsage (Step 8 — engine
//     protocol update), cost is calculated from actual input/output tokens.
//     Until then, a flat-rate fallback ($0.001/call) provides a conservative estimate.

import Foundation
import Observation

// MARK: - TokenUsage

/// Reported token consumption from a single engine call.
/// Defined here (alongside the cost estimator that uses it) rather than in AgentEngine.swift
/// to keep the cost math co-located with the rate limiter. When the AgentEngine protocol
/// is updated to return EngineResult (Step 8), this struct stays here and is imported there.
struct TokenUsage: Sendable {
    let inputTokens  : Int
    let outputTokens : Int

    /// Input tokens served from the model's prompt cache, when the backend reports it.
    /// Foundation Models exposes this via `response.usage.input.cachedTokenCount`
    /// (WWDC26). Cloud REST engines that don't surface caching leave this at 0.
    let cachedInputTokens: Int

    /// Output tokens spent on hidden reasoning, when the backend reports it.
    /// Foundation Models exposes this via `response.usage.output.reasoningTokenCount`
    /// (WWDC26). 0 when the backend doesn't separate reasoning from visible output.
    let reasoningOutputTokens: Int

    init(inputTokens: Int,
         outputTokens: Int,
         cachedInputTokens: Int = 0,
         reasoningOutputTokens: Int = 0) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cachedInputTokens = cachedInputTokens
        self.reasoningOutputTokens = reasoningOutputTokens
    }

    var totalTokens: Int { inputTokens + outputTokens }

    /// Anthropic Claude Haiku pricing as of early 2026:
    ///   Input:  $0.25 per million tokens
    ///   Output: $1.25 per million tokens
    var estimatedCostUSD: Double {
        let inputCost  = Double(inputTokens)  / 1_000_000 * 0.25
        let outputCost = Double(outputTokens) / 1_000_000 * 1.25
        return inputCost + outputCost
    }
}

// MARK: - RateLimitResult

/// The outcome of a `checkAndIncrement` call.
enum RateLimitResult {
    /// Call is allowed, no concerns.
    case allowed

    /// Call is allowed but the user is running low on their configured session budget.
    /// `remaining` is how many cloud calls are left after this one.
    case warning(remaining: Int)

    /// The session limit has been reached. The call should be blocked.
    /// The counter is NOT incremented when this is returned.
    case blocked
}

// MARK: - RateLimiter

@MainActor
@Observable
final class RateLimiter {

    // MARK: - Session Counters

    /// Total commands sent across all engine types this session.
    /// Shown in the console badge for informational purposes.
    private(set) var sessionCallCount: Int = 0

    /// Cloud-only call count — this is what the limit is applied against.
    /// Separate from sessionCallCount so on-device calls don't consume the quota.
    private(set) var cloudCallCount: Int = 0

    // MARK: - Token Tracking

    /// Accumulated input tokens from cloud engine calls this session.
    /// Updated via `recordTokens(_:)` after each successful engine result.
    private(set) var sessionInputTokens: Int = 0

    /// Accumulated output tokens from cloud engine calls this session.
    private(set) var sessionOutputTokens: Int = 0

    // MARK: - Computed Cost

    /// Estimated session cost in USD.
    ///
    /// When token data is available (after Step 8 engine update), this is calculated
    /// from actual input/output token counts. Until then, a $0.001/call flat rate
    /// is used as a conservative fallback for cloud calls.
    ///
    /// This is an ESTIMATE — actual billing may differ based on system prompt length,
    /// streaming behaviour, and Anthropic's current pricing.
    var estimatedCostUSD: Double {
        if sessionInputTokens > 0 || sessionOutputTokens > 0 {
            // Real token data available — use actual pricing
            let inputCost  = Double(sessionInputTokens)  / 1_000_000 * 0.25
            let outputCost = Double(sessionOutputTokens) / 1_000_000 * 1.25
            return inputCost + outputCost
        } else {
            // No token data yet — flat $0.001 per cloud call as conservative estimate
            return Double(cloudCallCount) * 0.001
        }
    }

    /// Formatted cost string for display in the console badge.
    /// Uses 3 decimal places to show sub-cent amounts clearly.
    var formattedCost: String {
        String(format: "$%.4f", estimatedCostUSD)
    }

    /// Short badge string combining call count and cost.
    /// Example: "3 calls · $0.0030"
    var badgeText: String {
        let callWord = cloudCallCount == 1 ? "call" : "calls"
        return "\(cloudCallCount) cloud \(callWord) · \(formattedCost)"
    }

    // MARK: - Rate Check

    /// Checks whether the next call is within budget, then increments counters.
    ///
    /// - Parameters:
    ///   - limit: The user-configured session limit from PrivacyManager.
    ///            Pass `0` to indicate unlimited (no block will ever fire).
    ///   - isCloudEngine: Whether this call targets a cloud engine.
    ///            Only cloud calls are counted toward the limit.
    ///
    /// - Returns: `.blocked` without incrementing if the limit is reached.
    ///            `.warning(remaining:)` if within 5 calls of the limit.
    ///            `.allowed` otherwise.
    func checkAndIncrement(limit: Int, isCloudEngine: Bool) -> RateLimitResult {
        // Always count total calls regardless of engine type
        sessionCallCount += 1

        guard isCloudEngine else {
            // On-device engines: count the call but never block
            return .allowed
        }

        // Cloud engine path: enforce limit if configured
        if limit > 0 {
            // Check BEFORE incrementing cloud count so we don't overshoot
            guard cloudCallCount < limit else {
                // Roll back the sessionCallCount increment — this call won't proceed
                sessionCallCount -= 1
                return .blocked
            }
            cloudCallCount += 1
            let remaining = limit - cloudCallCount
            return remaining <= 5 ? .warning(remaining: remaining) : .allowed
        } else {
            // limit == 0 → unlimited
            cloudCallCount += 1
            return .allowed
        }
    }

    // MARK: - Token Recording

    /// Called by AgentViewModel after each successful cloud engine result.
    /// Once the AgentEngine protocol returns EngineResult (Step 8), this receives
    /// actual token counts; until then callers pass the stub values from the engine.
    func recordTokens(_ usage: TokenUsage) {
        sessionInputTokens  += usage.inputTokens
        sessionOutputTokens += usage.outputTokens
    }

    // MARK: - Reset

    /// Resets all session counters.
    /// Called when the app moves to foreground (see AIAgentTestbedApp.onChange(scenePhase)).
    /// This gives each "usage session" a fresh start without requiring persistent storage.
    func reset() {
        sessionCallCount    = 0
        cloudCallCount      = 0
        sessionInputTokens  = 0
        sessionOutputTokens = 0
    }
}
