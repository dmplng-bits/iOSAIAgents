//
//  CoreMLEngine.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import Foundation

/// Structured stub that mirrors a real Core ML `MLTextClassifier` integration.
///
/// HOW TO SWAP IN A REAL MODEL:
/// 1. Create training data as CSV: `text,label` rows (labels match `IntentLabel` below)
/// 2. Open Create ML in Xcode → Text Classifier template → train → export .mlmodel
/// 3. Drag the .mlmodel into the Xcode project (check target membership)
/// 4. Replace the `classify(_:)` implementation with:
///      `try? YourModelName().prediction(text: input).label`
/// 5. The rest of the pipeline (label → NavigationTarget mapping) stays identical.
///
/// CURRENT STUB: Uses a lookup table that returns the same type of label strings
/// a real MLTextClassifier would produce, so surrounding code is production-correct.
struct CoreMLEngine: AgentEngine {

    let modelName = "Core ML Classifier (Stub)"

    // MARK: - Intent Labels
    // These match what your Create ML training data CSV labels should use exactly.

    private enum IntentLabel: String {
        case navigateHome     = "navigate_home"
        case navigateList     = "navigate_list"
        case navigateSettings = "navigate_settings"
        case filterItems      = "filter_items"
        case openDetail       = "open_detail"
        case showAlert        = "show_alert"
        case unknown          = "unknown"
    }

    // MARK: - Stub Classification Table
    // Production: replace classify(_:) with MLTextClassifier.prediction(text:).label

    private let intentTable: [(pattern: String, intent: IntentLabel)] = [
        ("home",        .navigateHome),
        ("go home",     .navigateHome),
        ("main screen", .navigateHome),
        ("overview",    .navigateHome),
        ("dashboard",   .navigateHome),
        ("list",        .navigateList),
        ("items",       .navigateList),
        ("inventory",   .navigateList),
        ("catalog",     .navigateList),
        ("browse",      .navigateList),
        ("settings",    .navigateSettings),
        ("preferences", .navigateSettings),
        ("configure",   .navigateSettings),
        ("api key",     .navigateSettings),
        ("filter",      .filterItems),
        ("search",      .filterItems),
        ("find",        .filterItems),
        ("look for",    .filterItems),
        ("detail",      .openDetail),
        ("open item",   .openDetail),
        ("view item",   .openDetail),
        ("about",       .openDetail),
        ("alert",       .showAlert),
        ("notify",      .showAlert),
        ("message",     .showAlert),
        ("say",         .showAlert),
    ]

    // MARK: - Interpret

    func interpret(command: String) async throws -> EngineResult {
        let normalized = command.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Simulate async inference latency (remove in production — real model is synchronous)
        try await Task.sleep(for: .milliseconds(80))

        // Core ML runs on-device — no API calls, no token concept.
        let action = mapLabel(classify(normalized), originalCommand: normalized)
        return EngineResult(action: action, tokenUsage: nil, toolCallCount: 0)
    }

    // MARK: - Classification

    /// Stub: returns the intent label for the first matching pattern.
    /// Production: `(try? YourModel().prediction(text: input).label).flatMap { IntentLabel(rawValue: $0) } ?? .unknown`
    private func classify(_ input: String) -> IntentLabel {
        for entry in intentTable {
            if input.contains(entry.pattern) {
                return entry.intent
            }
        }
        return .unknown
    }

    // MARK: - Label → AgentAction Mapping

    private func mapLabel(_ label: IntentLabel, originalCommand: String) -> AgentAction {
        switch label {
        case .navigateHome:
            return .navigate(.home)

        case .navigateList:
            return .navigate(.list)

        case .navigateSettings:
            return .navigate(.settings)

        case .filterItems:
            let triggers = ["filter by", "filter", "search for", "search", "find", "look for"]
            for trigger in triggers {
                if let range = originalCommand.range(of: trigger) {
                    let remainder = originalCommand[range.upperBound...]
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !remainder.isEmpty { return .navigate(.filter(remainder)) }
                }
            }
            return .navigate(.list)

        case .openDetail:
            let triggers = ["open item", "view item", "show item", "detail for", "detail of", "detail", "about",
            "open"]
            for trigger in triggers {
                if let range = originalCommand.range(of: trigger) {
                    let remainder = originalCommand[range.upperBound...]
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !remainder.isEmpty { return .navigate(.detail(remainder)) }
                }
            }
            return .navigate(.list)

        case .showAlert:
            let triggers = ["alert", "notify with", "notify", "message", "say"]
            for trigger in triggers {
                if let range = originalCommand.range(of: trigger) {
                    let remainder = originalCommand[range.upperBound...]
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !remainder.isEmpty { return .navigate(.showAlert(remainder)) }
                }
            }
            return .showInfo("CoreML classified this as an alert but found no message content.")

        case .unknown:
            return .unknown("CoreML classifier: no intent matched. Try 'go home', 'show list', or 'filter shoes'.")
        }
    }
}
