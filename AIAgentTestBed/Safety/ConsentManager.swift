// ConsentManager.swift
// AIAgentTestbed
// Created by Preet Singh on 2026-03-01
//
// Stores per-tool-category consent decisions and exposes them to the ReActEngine
// before any tool executes.
//
// Design mirrors iOS system permission APIs:
//   .notAsked  → show ConsentGateView (ask once)
//   .granted   → proceed immediately
//   .denied    → fail fast with explanation (don't ask again)
//
// Persistence: UserDefaults.
//   Consent decisions are preferences, not secrets, so UserDefaults is appropriate.
//   They persist across launches — the user isn't re-asked every session.
//   Individual categories can be reset from the Privacy Dashboard.

import Foundation
import Observation

// MARK: - ToolCategory

/// The categories of external access a ReAct agent tool may require.
/// Each case represents a distinct permission boundary that the user must
/// consciously approve before the tool is allowed to run.
enum ToolCategory: String, CaseIterable, Sendable {

    case webFetch  = "Web Fetch"   // URLSession GET to any external URL
    case shortcuts = "Shortcuts"   // URL scheme launch into Shortcuts.app
    case calendar  = "Calendar"    // EventKit read access (future tool)
    case contacts  = "Contacts"    // CNContactStore read access (future tool)
    case location  = "Location"    // CoreLocation (future tool)

    // MARK: - Display Properties (used by ConsentGateView)

    /// SF Symbol name for the permission icon in ConsentGateView.
    var systemImage: String {
        switch self {
        case .webFetch:  return "globe"
        case .shortcuts: return "square.and.arrow.up.on.square"
        case .calendar:  return "calendar"
        case .contacts:  return "person.2"
        case .location:  return "location"
        }
    }

    /// One-line description of what data the tool accesses.
    /// Shown in the ConsentGateView body and in the Privacy Dashboard consent list.
    var dataAccessDescription: String {
        switch self {
        case .webFetch:
            return "Fetch content from any URL on the internet via URLSession."
        case .shortcuts:
            return "Open and run Apple Shortcuts automations via URL scheme."
        case .calendar:
            return "Read event titles and dates from your Calendar (read-only)."
        case .contacts:
            return "Read names and email addresses from your Contacts (read-only)."
        case .location:
            return "Access your current GPS location via CoreLocation."
        }
    }

    /// Plain-English reason an AI agent would need this category.
    /// Shown in ConsentGateView to help the user make an informed decision.
    var agentUseDescription: String {
        switch self {
        case .webFetch:
            return "Allows the agent to look up live information — prices, weather, search results — and include it in its reasoning."
        case .shortcuts:
            return "Allows the agent to trigger your existing Shortcuts automations as part of a task."
        case .calendar:
            return "Allows the agent to answer questions like \"what do I have this afternoon?\" or schedule awareness."
        case .contacts:
            return "Allows the agent to address people by name and look up contact details you refer to."
        case .location:
            return "Allows the agent to answer location-aware questions or find nearby services."
        }
    }
}

// MARK: - ConsentStatus

/// The decision state for a single ToolCategory.
enum ConsentStatus: String, Sendable {
    case notAsked  // Default. ConsentGateView will be shown before tool runs.
    case granted   // User explicitly approved. Tool runs without interruption.
    case denied    // User explicitly refused. Tool fails fast; no re-prompt.
}

// MARK: - ConsentManager

@MainActor
@Observable
final class ConsentManager {

    // MARK: - Storage

    /// In-memory consent map, initialised from UserDefaults in `init()`.
    /// Keyed by `ToolCategory.rawValue` for UserDefaults compatibility.
    private var decisions: [String: ConsentStatus] = [:]

    // MARK: - Initialization

    init() {
        // Load persisted decisions for all known categories.
        // Missing keys default to .notAsked — new categories added in future
        // app versions automatically start in the "not yet asked" state.
        for category in ToolCategory.allCases {
            let key = userDefaultsKey(for: category)
            if let raw  = UserDefaults.standard.string(forKey: key),
               let status = ConsentStatus(rawValue: raw) {
                decisions[category.rawValue] = status
            }
            // If key is absent, decisions[category.rawValue] stays nil → .notAsked
        }
    }

    // MARK: - Queries

    /// Returns the current consent status for a tool category.
    /// `nil` in the decisions map is treated as `.notAsked`.
    func status(for category: ToolCategory) -> ConsentStatus {
        decisions[category.rawValue] ?? .notAsked
    }

    /// Convenience: true only when the user has explicitly granted this category.
    func isGranted(for category: ToolCategory) -> Bool {
        status(for: category) == .granted
    }

    // MARK: - Mutations

    /// Records a grant decision and persists it to UserDefaults.
    /// Called by ConsentGateView "Allow" button and Privacy Dashboard.
    func grant(_ category: ToolCategory) {
        set(.granted, for: category)
    }

    /// Records a denial decision and persists it to UserDefaults.
    /// Called by ConsentGateView "Deny" button.
    /// A denied category causes ReActEngine to throw `.consentDenied` immediately,
    /// without showing ConsentGateView again (respects the user's decision).
    func deny(_ category: ToolCategory) {
        set(.denied, for: category)
    }

    /// Resets a category back to `.notAsked`, removing the persisted entry.
    /// Called from the Privacy Dashboard so the user can reconsider a past decision.
    func reset(_ category: ToolCategory) {
        decisions.removeValue(forKey: category.rawValue)
        UserDefaults.standard.removeObject(forKey: userDefaultsKey(for: category))
    }

    /// Resets ALL categories to `.notAsked`.
    /// Useful for a "Reset All Permissions" button in the Privacy Dashboard.
    func resetAll() {
        for category in ToolCategory.allCases {
            reset(category)
        }
    }

    // MARK: - Private Helpers

    private func set(_ status: ConsentStatus, for category: ToolCategory) {
        decisions[category.rawValue] = status
        UserDefaults.standard.set(status.rawValue, forKey: userDefaultsKey(for: category))
    }

    /// Namespaced key to avoid collisions with other UserDefaults entries.
    private func userDefaultsKey(for category: ToolCategory) -> String {
        "consent_\(category.rawValue.lowercased().replacingOccurrences(of: " ", with: "_"))"
    }
}
