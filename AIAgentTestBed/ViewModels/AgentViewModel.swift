//
//  AgentViewModel.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import SwiftUI
import Observation

// MARK: - Alert Model

struct AgentAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

// MARK: - AgentViewModel

/// Central state hub for the agent testbed.
///
/// Owns: model selection, activity log, navigation state, API key, processing flag.
/// Shared as an `@Observable` singleton so App Intents can reach it without
/// receiving SwiftUI environment values (which the system doesn't provide to intents).
@MainActor
@Observable
final class AgentViewModel {

    // MARK: - Singleton Bridge for App Intents

    /// Set at app launch in `RootView.onAppear`. App Intents call
    /// `AgentViewModel.shared?.navigate(to:)` to trigger navigation.
    static var shared: AgentViewModel?

    // MARK: - API Key (Keychain-backed)

    /// True when an API key is physically present in the Keychain.
    /// Views observe this to show "Key saved ✓" vs "No key ⚠" badges without
    /// ever reading or displaying the raw secret.
    private(set) var claudeAPIKeyIsStored: Bool = false

    /// Non-nil when the most recent `saveAPIKey` call failed.
    /// Views display this as an inline error below the Save button.
    private(set) var apiKeySaveError: String?

    /// Saves the given key string to the Keychain.
    /// Validates basic format first (must start with "sk-ant").
    /// On success: clears `apiKeySaveError` and refreshes `claudeAPIKeyIsStored`.
    /// On failure: populates `apiKeySaveError` with a human-readable message.
    func saveAPIKey(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else {
            apiKeySaveError = "Key cannot be empty."
            return
        }
        guard trimmed.hasPrefix("sk-ant") else {
            apiKeySaveError = "Anthropic API keys start with \"sk-ant\". Check your key and try again."
            return
        }

        do {
            try KeychainManager.save(value: trimmed, account: KeychainManager.claudeAPIKeyAccount)
            apiKeySaveError = nil
            claudeAPIKeyIsStored = true
        } catch {
            apiKeySaveError = error.localizedDescription
        }
    }

    /// Removes the API key from the Keychain entirely.
    func deleteAPIKey() {
        KeychainManager.delete(account: KeychainManager.claudeAPIKeyAccount)
        claudeAPIKeyIsStored = false
        apiKeySaveError = nil
    }

    /// Reads the key from the Keychain for internal use (e.g. passing to an engine).
    /// Returns "" if no key has been stored. Never exposed as a var — prevents accidental
    /// binding of the raw secret into a view's live state.
    func loadAPIKey() -> String {
        KeychainManager.load(account: KeychainManager.claudeAPIKeyAccount) ?? ""
    }

    /// Selected model — persisted across launches via UserDefaults (not a secret).
    ///
    /// Must be a stored property (not computed) so `@Observable` can track
    /// mutations and re-render any view that reads `vm.selectedModel`.
    /// `didSet` persists the change; the initial value is loaded in `init()`.
    var selectedModel: AIModelOption {
        didSet {
            UserDefaults.standard.set(selectedModel.rawValue, forKey: Keys.selectedModel)
        }
    }

    // MARK: - Navigation State

    /// Drives TabView selection.
    var selectedTab: AppTab = .home

    /// Set by the engine result; cleared after `applyNavigation` processes it.
    var pendingNavigation: NavigationTarget?

    /// Detail item name — set when navigating to `.detail(name)`.
    var detailItemName: String?

    /// Active filter keyword — set when engine returns `.filter(keyword)`.
    var filterKeyword: String?

    // MARK: - App Lifecycle State

    /// Tracks whether the app is currently in the background.
    /// ContentView observes this to trigger auto-delete-log when PrivacyManager requests it.
    /// Set by `.onChange(of: scenePhase)` in AIAgentTestbedApp.
    var isInBackground: Bool = false

    // MARK: - Console State

    /// The text field content in `AgentConsoleView`.
    var commandText: String = ""

    /// Whether an engine call is in-flight.
    var isProcessing: Bool = false

    /// The last parsed result, shown inline in the console.
    var lastResult: AgentAction?

    /// Toast message shown when Foundation Models falls back on iOS < 26.
    var showsiOS26ToastMessage: String?

    /// Non-nil when the last command was truncated by PromptSanitizer.
    /// Shows a brief informational notice in AgentConsoleView (not a blocking alert).
    private(set) var sanitizationNotice: String?

    /// Non-nil when the rate limiter returned .warning on the last cloud call.
    /// Shows a non-blocking notice in AgentConsoleView so the user knows they're
    /// approaching their configured session limit.
    private(set) var rateLimitWarning: String?

    // MARK: - Alert State

    var presentedAlert: AgentAlert?
    var alertTitle: String { presentedAlert?.title ?? "" }

    // MARK: - PII Warning State

    /// Non-nil when a command was paused by Gate 5 (PII detection).
    /// AgentConsoleView shows a yellow banner with "Send Anyway / Cancel" while this is set.
    private(set) var pendingPIIWarning: PIIWarning?

    // MARK: - Consent State

    /// Non-nil when the ReActEngine threw `.consentRequired` for a tool category.
    /// ContentView observes this to present ConsentGateView as a sheet.
    /// Cleared when the user grants or denies via ConsentGateView.
    private(set) var pendingConsentCategory: ToolCategory?

    // MARK: - Activity Log

    var log: [AgentLogEntry] = []

    // MARK: - UserDefaults Keys (preferences only — not secrets)

    private enum Keys {
        static let selectedModel  = "agent_selected_model"
    }

    // MARK: - Initialization

    init() {
        // Seed the selected model from UserDefaults so the choice persists
        // across launches. Falling back to `.keyword` keeps the app usable
        // offline on first run.
        let raw = UserDefaults.standard.string(forKey: Keys.selectedModel) ?? ""
        self.selectedModel = AIModelOption(rawValue: raw) ?? .keyword

        // Seed the stored-key indicator from Keychain on launch so views can
        // immediately show the correct badge without the user opening Settings first.
        claudeAPIKeyIsStored = KeychainManager.exists(account: KeychainManager.claudeAPIKeyAccount)
    }

    // MARK: - Command Dispatch

    /// Called when the user taps Send in `AgentConsoleView`.
    /// Safety objects are injected as parameters so AgentViewModel has no SwiftUI
    /// environment dependency — clean separation that also makes unit testing easy.
    func submitCommand(privacy: PrivacyManager, rateLimiter: RateLimiter, consentManager: ConsentManager) async {
        let command = commandText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !command.isEmpty, !isProcessing else { return }

        rateLimitWarning = nil  // clear previous warning each time user sends

        // ── Gate 0: Rate limit ────────────────────────────────────────────────
        // Checked FIRST, before any other processing, so we don't run the PII
        // scanner or sanitizer unnecessarily on a blocked call.
        // `maxDailyAPIRequests == 0` means unlimited — rateLimiter treats it that way.
        let limitResult = rateLimiter.checkAndIncrement(
            limit:         privacy.maxDailyAPIRequests,
            isCloudEngine: selectedModel.requiresNetwork
        )
        switch limitResult {
        case .blocked:
            presentedAlert = AgentAlert(
                title: "Session Limit Reached",
                message: "You've reached your configured session limit of \(privacy.maxDailyAPIRequests) cloud API calls. You can increase or remove this limit in Settings → Privacy, or it will reset when you next open the app."
            )
            return
        case .warning(let remaining):
            let callWord = remaining == 1 ? "call" : "calls"
            rateLimitWarning = "\(remaining) cloud \(callWord) remaining this session."
            // Falls through — the call is still allowed
        case .allowed:
            break
        }

        // ── Gate 1: Privacy Mode ──────────────────────────────────────────────
        // If the user has enabled Privacy Mode, all cloud engines are blocked.
        // We show an informative alert instead of silently failing.
        if privacy.isEngineBlocked(selectedModel) {
            presentedAlert = AgentAlert(
                title: "Privacy Mode Active",
                message: "\(selectedModel.rawValue) sends data to \(selectedModel.dataDestination). Disable Privacy Mode in Settings → Privacy to use cloud engines."
            )
            return
        }

        // ── Gate 2: Apple model iOS version ───────────────────────────────────
        if selectedModel == .foundationModels {
            if #unavailable(iOS 26) {
                showsiOS26ToastMessage = "Apple Intelligence requires iOS 26+. Falling back to Keyword Matcher."
                // Falls through — factory handles degradation automatically
            }
        }
        if selectedModel == .privateCloudCompute {
            if #unavailable(iOS 26.4) {
                showsiOS26ToastMessage = "Private Cloud Compute requires iOS 26.4+. Falling back to Keyword Matcher."
                // Falls through — factory handles degradation automatically
            }
        }

        // ── Gate 3: API key required (Claude API and ReAct both call Anthropic) ─
        if selectedModel.requiresAPIKey && !claudeAPIKeyIsStored {
            presentedAlert = AgentAlert(
                title: "API Key Required",
                message: "Open the Settings tab and enter your Anthropic API key to use Claude."
            )
            return
        }

        // ── Gate 4: Prompt sanitization ───────────────────────────────────────
        // Run BEFORE PII detection so we scan the already-cleaned text.
        // Injection → hard block (alert + return).
        // Truncation → soft limit (proceed with trimmed text, show a notice).
        sanitizationNotice = nil  // clear any previous notice
        let sanitizedCommand: String
        switch PromptSanitizer().sanitize(command) {
        case .injectionDetected(let phrase):
            presentedAlert = AgentAlert(
                title: "Input Blocked",
                message: "Your command contains a phrase associated with prompt injection: \"\(phrase)\". Please rephrase your request."
            )
            return
        case .truncated(let safe, let originalLength):
            sanitizedCommand = safe
            sanitizationNotice = "Command truncated from \(originalLength) to \(PromptSanitizer.maxInputLength) characters."
        case .clean(let safe):
            sanitizedCommand = safe
        }

        // ── Gate 5: PII detection (cloud engines only) ────────────────────────
        // Only scan when:
        //   (a) the selected engine sends data over the network, AND
        //   (b) the user has opted in to PII warnings (default: true)
        //
        // If PII is found we pause here and wait for the user to decide.
        // The command text stays in commandText so the user can see what they typed.
        // confirmPIISend() / cancelPIISend() pick up from here.
        if selectedModel.requiresNetwork && privacy.warnOnPIIDetected {
            let findings = PIIDetector().scan(sanitizedCommand)
            if !findings.isEmpty {
                // Store the sanitized command — if user confirms, we send the clean version
                pendingPIIWarning = PIIWarning(command: sanitizedCommand, findings: findings)
                return  // ← paused; execution resumes via confirmPIISend()
            }
        }

        // All gates passed — clear the field and run the engine
        commandText = ""
        await executeCommand(sanitizedCommand, privacy: privacy, rateLimiter: rateLimiter, consentManager: consentManager)
    }

    // MARK: - PII Confirmation

    /// Called when the user taps "Send Anyway" on the PII warning banner.
    /// Clears the pending warning and proceeds with the original command,
    /// skipping the PII gate (the user has already been informed and the call
    /// was already counted against the rate limit in submitCommand).
    func confirmPIISend(privacy: PrivacyManager, rateLimiter: RateLimiter, consentManager: ConsentManager) async {
        guard let warning = pendingPIIWarning else { return }
        pendingPIIWarning = nil
        commandText = ""
        await executeCommand(warning.command, privacy: privacy, rateLimiter: rateLimiter, consentManager: consentManager)
    }

    /// Called when the user taps "Cancel" on the PII warning banner.
    /// Discards the pending command entirely.
    func cancelPIISend() {
        pendingPIIWarning = nil
        commandText = ""
    }

    // MARK: - Engine Execution (private)

    /// Runs the selected engine on `command` and updates log + navigation state.
    /// All safety gates have already been checked by the caller.
    /// The `privacy` parameter controls activity logging.
    /// The `consentManager` is forwarded to ReActEngine so it can gate tool calls.
    private func executeCommand(_ command: String, privacy: PrivacyManager, rateLimiter: RateLimiter, consentManager: ConsentManager) async {
        isProcessing = true

        let start  = Date()
        let engine = AgentEngineFactory.makeEngine(for: selectedModel, apiKey: loadAPIKey(), consentManager: consentManager)

        do {
            let result    = try await engine.interpret(command: command)
            let latencyMs = Int(Date().timeIntervalSince(start) * 1000)

            lastResult = result.action

            // Record token usage in the rate limiter so cost estimate switches
            // from the flat-rate fallback to actual token-based pricing.
            // Only billed engines carry a dollar cost — Foundation Models and
            // Private Cloud Compute now report token counts too (WWDC26) but run
            // for free, so their tokens stay out of the cost estimator and are
            // surfaced per-entry in the activity log instead.
            if let usage = result.tokenUsage, selectedModel.incursCloudCost {
                rateLimiter.recordTokens(usage)
            }

            // Respect the "activity logging" preference — if OFF, results still appear
            // in the console (lastResult) but are never persisted to the log list.
            if privacy.isActivityLoggingEnabled {
                log.insert(AgentLogEntry(
                    id:            UUID(),
                    timestamp:     Date(),
                    model:         selectedModel,
                    input:         command,
                    output:        result.action,
                    latencyMs:     latencyMs,
                    tokenUsage:    result.tokenUsage,
                    toolCallCount: result.toolCallCount
                ), at: 0)
            }

            pendingNavigation = actionToTarget(result.action)

        } catch AgentEngineError.consentRequired(let category) {
            // ReActEngine needs consent before running a tool.
            // Store the category — ContentView will present ConsentGateView.
            // The command is NOT logged (it hasn't completed).
            pendingConsentCategory = category
            isProcessing = false
            return

        } catch AgentEngineError.consentDenied(let category) {
            // User previously denied this tool category. Show a clear explanation,
            // but do NOT re-show ConsentGateView (respect the prior decision).
            let latencyMs = Int(Date().timeIntervalSince(start) * 1000)
            let failAction = AgentAction.unknown("\(category.rawValue) access is denied. Reset in Settings → Privacy → Tool Consent.")
            lastResult = failAction
            if privacy.isActivityLoggingEnabled {
                log.insert(AgentLogEntry(
                    id: UUID(), timestamp: Date(), model: selectedModel,
                    input: command, output: failAction, latencyMs: latencyMs,
                    tokenUsage: nil, toolCallCount: 0
                ), at: 0)
            }

        } catch {
            let latencyMs = Int(Date().timeIntervalSince(start) * 1000)
            let failAction = AgentAction.unknown("Error: \(error.localizedDescription)")
            lastResult = failAction

            // Failed calls still get a log entry so the user can see what went wrong.
            // tokenUsage is nil (the call failed before usage was reported).
            if privacy.isActivityLoggingEnabled {
                log.insert(AgentLogEntry(
                    id:            UUID(),
                    timestamp:     Date(),
                    model:         selectedModel,
                    input:         command,
                    output:        failAction,
                    latencyMs:     latencyMs,
                    tokenUsage:    nil,
                    toolCallCount: 0
                ), at: 0)
            }
        }

        isProcessing = false
    }

    // MARK: - Consent Gate Actions

    /// Called by ConsentGateView "Allow" button.
    /// Updates ConsentManager and clears the pending category so the sheet dismisses.
    func grantConsent(for category: ToolCategory, consentManager: ConsentManager) {
        consentManager.grant(category)
        pendingConsentCategory = nil
    }

    /// Called by ConsentGateView "Deny" button.
    func denyConsent(for category: ToolCategory, consentManager: ConsentManager) {
        consentManager.deny(category)
        pendingConsentCategory = nil
    }

    /// Called when the consent sheet is dismissed without a decision (swipe-to-dismiss).
    /// Clears the pending category — consent stays `.notAsked` so the gate will
    /// reappear the next time the user tries the same tool.
    func dismissConsentGate() {
        pendingConsentCategory = nil
    }

    // MARK: - Navigation Application

    /// Translates an `AgentAction` into a `NavigationTarget` for pending navigation.
    private func actionToTarget(_ action: AgentAction) -> NavigationTarget? {
        switch action {
        case .navigate(let target):
            return target
        case .showInfo(let text):
            presentedAlert = AgentAlert(title: "Agent Info", message: text)
            return nil
        case .unknown:
            return nil
        }
    }

    /// Called by the `.onChange(of: pendingNavigation)` modifier in ContentView.
    /// Applies the target to actual app state and clears the pending value.
    func applyNavigation(_ target: NavigationTarget) {
        defer { pendingNavigation = nil }

        switch target {
        case .home:
            selectedTab = .home

        case .list:
            filterKeyword = nil
            selectedTab = .list

        case .detail(let name):
            detailItemName = name
            selectedTab = .list

        case .settings:
            selectedTab = .settings

        case .filter(let keyword):
            filterKeyword = keyword
            selectedTab = .list

        case .showAlert(let message):
            presentedAlert = AgentAlert(title: "Agent", message: message)
        }
    }

    /// Called by App Intents to trigger navigation from outside SwiftUI.
    func navigate(to target: NavigationTarget) {
        pendingNavigation = target
    }

    // MARK: - Alert

    func dismissAlert() {
        presentedAlert = nil
    }

    func clearSanitizationNotice() {
        sanitizationNotice = nil
    }

    // MARK: - Log Management

    func clearLog() {
        log.removeAll()
        lastResult = nil
    }
}
