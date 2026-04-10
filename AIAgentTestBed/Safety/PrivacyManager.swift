// PrivacyManager.swift
// AIAgentTestbed
// Created by Preet Singh on 2026-03-01
//
// Central store for all user-configurable privacy preferences.
//
// Design decisions:
//   @MainActor  — All SwiftUI state mutations must be on the main thread.
//                 Annotating the class means every property access is automatically
//                 safe without sprinkling `await MainActor.run { }` in callers.
//
//   @Observable — Only views that READ a specific property re-render when it changes.
//                 A view showing the Privacy Dashboard re-renders on toggle flips;
//                 AgentConsoleView showing token counts does NOT re-render just because
//                 the user toggled autoDeleteLogOnBackground.
//
//   UserDefaults — These are preferences, not secrets. They can safely be backed up
//                  to iCloud (user wants their settings restored after reinstall).
//                  Secrets (API key) go to Keychain; preferences go to UserDefaults.

import SwiftUI
import Observation

@MainActor
@Observable
final class PrivacyManager {

    // MARK: - Privacy Mode

    /// When ON: all cloud-based engines (Claude API, ReAct) are blocked globally.
    /// The engine picker in Settings grays them out and shows a lock overlay.
    /// This is the "nuclear option" for users who want to guarantee nothing leaves the device.
    var isPrivacyModeEnabled: Bool {
        didSet { UserDefaults.standard.set(isPrivacyModeEnabled, forKey: Keys.isPrivacyModeEnabled) }
    }

    // MARK: - Activity Logging

    /// When OFF: `AgentViewModel.log` is never appended to.
    /// Useful for users who want to send commands without a local history trail.
    var isActivityLoggingEnabled: Bool {
        didSet { UserDefaults.standard.set(isActivityLoggingEnabled, forKey: Keys.isActivityLoggingEnabled) }
    }

    /// When ON: `AgentViewModel.clearLog()` is called whenever the app moves to background.
    /// Prevents history appearing if someone picks up an unlocked device.
    var autoDeleteLogOnBackground: Bool {
        didSet { UserDefaults.standard.set(autoDeleteLogOnBackground, forKey: Keys.autoDeleteLogOnBackground) }
    }

    // MARK: - PII Detection

    /// When ON: if the PIIDetector finds personal data in a command before it's sent to a
    /// cloud engine, a warning banner appears with "Send anyway / Cancel".
    /// Only applies to cloud engines — on-device engines never transmit data.
    var warnOnPIIDetected: Bool {
        didSet { UserDefaults.standard.set(warnOnPIIDetected, forKey: Keys.warnOnPIIDetected) }
    }

    // MARK: - Rate Limiting

    /// Maximum cloud API calls allowed per session. 0 = unlimited.
    /// Checked by RateLimiter.checkAndIncrement(limit:isCloudEngine:).
    /// Stored as an Int in UserDefaults — no special encoding needed.
    var maxDailyAPIRequests: Int {
        didSet { UserDefaults.standard.set(maxDailyAPIRequests, forKey: Keys.maxDailyAPIRequests) }
    }

    // MARK: - Transparency

    /// When ON: every result row in `AgentConsoleView` shows a small pill badge
    /// indicating where the command was processed ("On-Device", "Anthropic", etc.).
    /// Helps users build intuition about which engines call the network.
    var showDataDestinationBadge: Bool {
        didSet { UserDefaults.standard.set(showDataDestinationBadge, forKey: Keys.showDataDestinationBadge) }
    }

    /// When ON: `NetworkLogger` captures metadata (URL, sizes, latency) for every
    /// outbound request. Users can inspect the log from the Privacy Dashboard.
    /// Defaults to OFF — logging has a minor memory cost and most users won't need it.
    var isNetworkInspectorEnabled: Bool {
        didSet { UserDefaults.standard.set(isNetworkInspectorEnabled, forKey: Keys.isNetworkInspectorEnabled) }
    }

    // MARK: - Initialization

    init() {
        // Read persisted values from UserDefaults, falling back to safe defaults.
        // We use `register(defaults:)` instead of nil-coalescing so that any new
        // preference added later automatically gets its default on first launch
        // without needing a separate migration step.
        let defaults: [String: Any] = [
            Keys.isPrivacyModeEnabled:      false,
            Keys.isActivityLoggingEnabled:  true,
            Keys.autoDeleteLogOnBackground: false,
            Keys.maxDailyAPIRequests:       0,      // 0 = unlimited by default
            Keys.warnOnPIIDetected:         true,   // ON by default — warn before cloud send
            Keys.showDataDestinationBadge:  true,   // ON by default — transparency is good UX
            Keys.isNetworkInspectorEnabled: false,  // OFF by default — opt-in feature
        ]
        UserDefaults.standard.register(defaults: defaults)

        // Read the now-guaranteed values (register ensures keys always exist)
        isPrivacyModeEnabled      = UserDefaults.standard.bool(forKey: Keys.isPrivacyModeEnabled)
        isActivityLoggingEnabled  = UserDefaults.standard.bool(forKey: Keys.isActivityLoggingEnabled)
        autoDeleteLogOnBackground = UserDefaults.standard.bool(forKey: Keys.autoDeleteLogOnBackground)
        maxDailyAPIRequests       = UserDefaults.standard.integer(forKey: Keys.maxDailyAPIRequests)
        warnOnPIIDetected         = UserDefaults.standard.bool(forKey: Keys.warnOnPIIDetected)
        showDataDestinationBadge  = UserDefaults.standard.bool(forKey: Keys.showDataDestinationBadge)
        isNetworkInspectorEnabled = UserDefaults.standard.bool(forKey: Keys.isNetworkInspectorEnabled)
    }

    // MARK: - Computed Helpers

    /// Convenience for checking whether a given engine option is blocked.
    /// Cloud engines are blocked when Privacy Mode is ON.
    /// Called by AgentConsoleView (send button) and ModelPickerView (lock overlay).
    func isEngineBlocked(_ model: AIModelOption) -> Bool {
        isPrivacyModeEnabled && model.requiresNetwork
    }

    // MARK: - UserDefaults Keys

    private enum Keys {
        static let isPrivacyModeEnabled      = "privacy_mode_enabled"
        static let isActivityLoggingEnabled  = "privacy_logging_enabled"
        static let autoDeleteLogOnBackground = "privacy_auto_delete_on_background"
        static let maxDailyAPIRequests       = "privacy_max_daily_api_requests"
        static let warnOnPIIDetected         = "privacy_warn_pii"
        static let showDataDestinationBadge  = "privacy_show_destination_badge"
        static let isNetworkInspectorEnabled = "privacy_network_inspector"
    }
}
