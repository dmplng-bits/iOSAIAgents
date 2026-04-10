//
//  ShortcutRunnerTool.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import UIKit

/// Launches an Apple Shortcut by name via the `shortcuts://run-shortcut?name=` URL scheme.
///
/// The launch is fire-and-forget — we don't wait for the Shortcut to finish
/// (Shortcuts runs in its own process; there's no completion callback via URL scheme).
///
/// Consent required: `.shortcuts` — the user must explicitly allow the agent to open
/// external apps before this tool can run.
struct ShortcutRunnerTool: AgentTool {

    let name        = "run_shortcut"
    let description = "Run an Apple Shortcut by its exact name using the Shortcuts URL scheme. The shortcut must already exist in the user's Shortcuts library."
    let requiredConsent: ToolCategory? = .shortcuts

    var inputSchema: ToolInputSchema {
        ToolInputSchema(
            properties: [
                "name": ToolProperty(
                    type: "string",
                    description: "The exact name of the Shortcut to run, matching the name shown in the Shortcuts app."
                )
            ],
            required: ["name"]
        )
    }

    func execute(inputJSON: String) async throws -> String {
        guard let data = inputJSON.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let shortcutName = json["name"] as? String,
              !shortcutName.isEmpty else {
            return "Shortcut error: missing or empty 'name' field."
        }

        guard let encoded = shortcutName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "shortcuts://run-shortcut?name=\(encoded)") else {
            return "Shortcut error: could not build launch URL for '\(shortcutName)'."
        }

        // UIApplication.shared.open requires @MainActor.
        // Task { @MainActor in } schedules the URL open on the main actor
        // without blocking the tool from returning immediately.
        Task { @MainActor in
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }

        return "Launched Shortcut '\(shortcutName)'. (Runs in the background — no confirmation is returned by the URL scheme.)"
    }
}
