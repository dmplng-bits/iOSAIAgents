//
//  AgentShortcuts.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import AppIntents

/// Registers App Shortcuts with Siri and the Shortcuts app.
/// Apple allows a maximum of 10 App Shortcuts per app.
struct AgentShortcuts: AppShortcutsProvider {

    static var appShortcuts: [AppShortcut] {

        // 1. Navigate to a tab
        AppShortcut(
            intent: NavigateToTabIntent(),
            phrases: [
                "Go to home in \(.applicationName)",
                "Open list in \(.applicationName)",
                "Open settings in \(.applicationName)",
                "Navigate to \(\.$tab) in \(.applicationName)",
            ],
            shortTitle: "Navigate to Tab",
            systemImageName: "arrow.right.circle"
        )

        // 2. Filter items by keyword
        AppShortcut(
            intent: FilterItemsIntent(),
            phrases: [
                "Filter items in \(.applicationName)",
                "Search items in \(.applicationName)",
            ],
            shortTitle: "Filter Items",
            systemImageName: "line.3.horizontal.decrease.circle"
        )
    }
}
