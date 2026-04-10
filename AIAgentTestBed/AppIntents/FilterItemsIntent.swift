//
//  FilterItemsIntent.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import AppIntents

/// App Intent: Filter the item list by keyword via Siri or Shortcuts.
/// Example phrase: "Filter items by shoes in AIAgentTestbed"
struct FilterItemsIntent: AppIntent {

    static let title: LocalizedStringResource = "Filter Items"

    static let description = IntentDescription(
        "Filter the item list by a keyword in AIAgentTestbed",
        categoryName: "Navigation"
    )

    static let openAppWhenRun: Bool = true

    // MARK: - Parameters

    @Parameter(
        title: "Keyword",
        description: "The keyword to filter items by",
        requestValueDialog: "What keyword should I filter by?"
    )
    var keyword: String

    // MARK: - Perform

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        AgentViewModel.shared?.navigate(to: .filter(keyword))
        return .result(dialog: "Filtering items by \"\(keyword)\" in AIAgentTestbed")
    }
}
