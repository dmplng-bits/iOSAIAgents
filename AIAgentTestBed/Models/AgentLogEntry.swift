//
//  AgentLogEntry.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import Foundation

/// A single entry in the activity log shown in `ActivityLogView`.
struct AgentLogEntry: Identifiable {
    let id: UUID
    let timestamp: Date
    let model: AIModelOption
    let input: String
    let output: AgentAction
    let latencyMs: Int

    /// Token usage from the engine call. nil for on-device engines.
    /// When non-nil, ActivityLogView shows "↑128 ↓47 tokens" beneath the result.
    let tokenUsage: TokenUsage?

    /// Number of tool calls made during this result (0 for single-shot engines,
    /// ≥1 for ReActEngine). Shown as a "⚙ 3 tools" badge in ActivityLogView.
    let toolCallCount: Int

    // MARK: - Convenience

    var isSuccess: Bool { output.isSuccess }

    var formattedTime: String {
        timestamp.formatted(date: .omitted, time: .standard)
    }

    /// Short token summary string for display. nil if no token data.
    var tokenSummary: String? {
        guard let usage = tokenUsage else { return nil }
        return "↑\(usage.inputTokens) ↓\(usage.outputTokens) tokens"
    }
}
