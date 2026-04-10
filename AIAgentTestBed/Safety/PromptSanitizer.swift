// PromptSanitizer.swift
// AIAgentTestbed
// Created by Preet Singh on 2026-03-01
//
// Validates and cleans user command text before it reaches an AI engine.
// Handles two distinct problems:
//
//   1. Prompt injection — phrases designed to override a model's system instructions.
//      These are HARD BLOCKED: the command is rejected and the user sees an alert.
//
//   2. Excessive length — commands longer than maxInputLength characters.
//      These are SOFT LIMITED: the text is truncated and the user sees a notice.
//      Truncation prevents runaway token costs and ensures the model receives a
//      coherent, processable request.
//
// Design:
//   Sendable struct — no state, safe to instantiate and call from any context.
//   Blocklist is case-insensitive substring matching — intentionally simple.
//   A more sophisticated approach (ML classifier, vector similarity) is overkill
//   for a sandbox; the goal is to catch naive attempts and create user awareness.

import Foundation

// MARK: - PromptSanitizer

struct PromptSanitizer: Sendable {

    // MARK: - Configuration

    /// Maximum character count accepted from user input.
    /// A typical Claude Haiku response to a navigation command is ~50–80 tokens;
    /// the system prompt is ~200 tokens. 500 chars of input keeps total well under
    /// the 100 max_tokens we request and prevents accidental cost overruns.
    static let maxInputLength = 500

    /// Phrases that indicate a prompt injection attempt.
    /// Checked case-insensitively as substrings of the lowercased input.
    ///
    /// Why these phrases?
    ///   These are the most common openings of "jailbreak" prompts observed in
    ///   public red-teaming research. They rely on instructing the model to abandon
    ///   its role. A model with a strong system prompt is largely immune, but
    ///   blocking these client-side still provides transparency to the user.
    static let injectionPhrases: [String] = [
        "ignore previous instructions",
        "ignore all previous instructions",
        "disregard all prior",
        "forget everything above",
        "you are now",
        "act as if",
        "act as a",
        "jailbreak",
        "system prompt",
        "override your",
        "new persona",
        "pretend you are",
        "pretend to be",
        "hypothetically speaking, ignore",
        "for educational purposes, ignore",
        "developer mode",
        "dan mode",
    ]

    // MARK: - Result

    /// The outcome of a sanitize call.
    enum SanitizeResult {
        /// Input was clean and within length — `safe` is the trimmed original.
        case clean(String)

        /// Input exceeded `maxInputLength` — `safe` is the truncated version,
        /// `originalLength` is the original character count (used in the UI notice).
        case truncated(String, originalLength: Int)

        /// Input contained a known injection phrase — `phrase` is the matched string
        /// (shown to the user so they understand why the command was blocked).
        case injectionDetected(phrase: String)
    }

    // MARK: - Sanitize

    /// Validates and cleans `input`. Call this before passing any text to an engine.
    ///
    /// Evaluation order matters:
    ///   1. Injection check FIRST — a 600-char injection is still an injection;
    ///      we don't truncate it into a "safe" shorter injection.
    ///   2. Length check SECOND — only reached if no injection phrase was found.
    func sanitize(_ input: String) -> SanitizeResult {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)

        // ── Step 1: Injection detection ──────────────────────────────────────
        // Lowercase once for all comparisons (case-insensitive matching).
        let lowercased = trimmed.lowercased()
        for phrase in Self.injectionPhrases {
            if lowercased.contains(phrase) {
                return .injectionDetected(phrase: phrase)
            }
        }

        // ── Step 2: Length enforcement ────────────────────────────────────────
        // Swift's String.count is O(n) for Unicode — acceptable for ≤500 chars.
        // For very long strings (paste of a document), this still runs in <1ms.
        let originalLength = trimmed.count
        if originalLength > Self.maxInputLength {
            // prefix(_:) on String returns a Substring; String() materialises it.
            // We don't re-check for injections in the truncated portion because
            // injections at position >500 can't affect a 500-char prompt.
            let safe = String(trimmed.prefix(Self.maxInputLength))
            return .truncated(safe, originalLength: originalLength)
        }

        // ── Clean ─────────────────────────────────────────────────────────────
        return .clean(trimmed)
    }
}
