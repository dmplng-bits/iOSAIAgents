//
//  KeywordMatchEngine.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import Foundation

/// Deterministic regex/keyword matcher. Zero dependencies. Always works.
/// Serves as the baseline and fallback for other engines.
///
/// Strategy:
/// 1. Normalize input to lowercase
/// 2. Check for navigation intent keywords in priority order
/// 3. Extract optional string parameters (item names, filter terms)
/// 4. Return `.unknown` if no pattern matches
struct KeywordMatchEngine: AgentEngine {

    let modelName = "Keyword Matcher"

    // MARK: - Keyword Tables

    private let homeKeywords     = ["home", "main", "start", "beginning", "dashboard", "overview"]
    private let listKeywords     = ["list", "items", "inventory", "browse", "show all", "catalog"]
    private let settingsKeywords = ["settings", "config", "configure", "preferences", "api", "key"]

    // MARK: - Interpret

    func interpret(command: String) async throws -> EngineResult {
        let normalized = command.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Keyword matching runs entirely on-device — no tokens, no cost.
        // tokenUsage is nil; callers treat nil as "free, on-device".
        let action: AgentAction

        // 1. Detail — highest specificity, check before generic list
        if let detailName = extractDetailTarget(from: normalized) {
            action = .navigate(.detail(detailName))
        }
        // 2. Filter — check before generic list navigation
        else if let keyword = extractFilterKeyword(from: normalized) {
            action = .navigate(.filter(keyword))
        }
        // 3. Alert
        else if let message = extractAlertMessage(from: normalized) {
            action = .navigate(.showAlert(message))
        }
        // 4. Home
        else if homeKeywords.contains(where: { normalized.contains($0) }) {
            action = .navigate(.home)
        }
        // 5. Settings
        else if settingsKeywords.contains(where: { normalized.contains($0) }) {
            action = .navigate(.settings)
        }
        // 6. List (general navigation)
        else if listKeywords.contains(where: { normalized.contains($0) }) {
            action = .navigate(.list)
        }
        else {
            action = .unknown("No pattern matched. Try: 'go home', 'show list', 'filter shoes', 'open item Nike Air'")
        }

        return EngineResult(action: action, tokenUsage: nil, toolCallCount: 0)
    }

    // MARK: - Parameter Extraction

    private func extractDetailTarget(from input: String) -> String? {
        let patterns = [
            #"open item\s+(.+)"#,
            #"view item\s+(.+)"#,
            #"show item\s+(.+)"#,
            #"detail(?:s)?\s+(?:for|of|about)?\s*(.+)"#,
            #"about\s+(.+)"#
        ]

        for pattern in patterns {
            if let match = try? Regex(pattern).firstMatch(in: input),
               let capture = match.output[1].substring {
                let name = String(capture).trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { return name }
            }
        }
        return nil
    }

    private func extractFilterKeyword(from input: String) -> String? {
        let patterns = [
            #"filter\s+(?:by\s+)?(.+)"#,
            #"search\s+(?:for\s+)?(.+)"#,
            #"find\s+(.+)"#,
            #"look\s+for\s+(.+)"#,
            #"show\s+me\s+(?:the\s+)?(.+)"#
        ]

        // Avoid matching "show me the list" → list navigation words should not become filters
        let listWords: Set<String> = ["list", "items", "all items", "everything", "inventory", "catalog"]

        for pattern in patterns {
            if let match = try? Regex(pattern).firstMatch(in: input),
               let capture = match.output[1].substring {
                let keyword = String(capture).trimmingCharacters(in: .whitespacesAndNewlines)
                if !keyword.isEmpty && !listWords.contains(keyword) {
                    return keyword
                }
            }
        }
        return nil
    }

    private func extractAlertMessage(from input: String) -> String? {
        let patterns = [
            #"alert\s+(?:me\s+)?(?:with\s+)?(?:message\s+)?[:\-]?\s*(.+)"#,
            #"say\s+[:\-]?\s*(.+)"#,
            #"tell\s+me\s+[:\-]?\s*(.+)"#,
            #"notify\s+(?:me\s+)?(?:with\s+)?(.+)"#
        ]

        for pattern in patterns {
            if let match = try? Regex(pattern).firstMatch(in: input),
               let capture = match.output[1].substring {
                let message = String(capture).trimmingCharacters(in: .whitespacesAndNewlines)
                if !message.isEmpty { return message }
            }
        }
        return nil
    }
}
