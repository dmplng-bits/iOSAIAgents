//
//  NavigateToTabIntent.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import AppIntents
import SwiftUI

/// App Intent: Navigate to a named tab via Siri or Shortcuts.
/// Example phrase: "Go to list in AIAgentTestbed"
struct NavigateToTabIntent: AppIntent {

    static let title: LocalizedStringResource = "Navigate to Tab"

    static let description = IntentDescription(
        "Navigate to a specific tab in AIAgentTestbed",
        categoryName: "Navigation"
    )

    static let openAppWhenRun: Bool = true

    // MARK: - Parameters

    @Parameter(
        title: "Tab",
        description: "The tab to navigate to",
        requestValueDialog: "Which tab would you like to open?"
    )
    var tab: TabEntity

    // MARK: - Perform

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let target: NavigationTarget = switch tab.id {
        case "home":     .home
        case "list":     .list
        case "settings": .settings
        default:         .home
        }

        AgentViewModel.shared?.navigate(to: target)
        return .result(dialog: "Opening \(tab.displayString) in AIAgentTestbed")
    }
}

// MARK: - Tab Entity

/// Typed entity for the tab parameter — provides Siri with enumerated options.
struct TabEntity: AppEntity {

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Tab")
    static let defaultQuery = TabEntityQuery()

    var id: String
    var displayString: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: LocalizedStringResource(stringLiteral: displayString))
    }

    static let allTabs: [TabEntity] = [
        TabEntity(id: "home",     displayString: "Home"),
        TabEntity(id: "list",     displayString: "List"),
        TabEntity(id: "settings", displayString: "Settings"),
    ]
}

// MARK: - Tab Entity Query

struct TabEntityQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [TabEntity] {
        TabEntity.allTabs.filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [TabEntity] {
        TabEntity.allTabs
    }
}
