//
//  AIAgentTestbedApp.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import SwiftUI
import AppIntents

@main
struct AIAgentTestbedApp: App {

    // MARK: - Shared State

    /// Singleton ViewModel shared between SwiftUI views and AppIntents.
    /// App Intents are instantiated by the system and cannot receive SwiftUI
    /// environment values, so a shared @Observable instance bridges the gap.
    /// This is an intentional, documented pattern for sandbox apps.
    @State private var agentViewModel = AgentViewModel()

    /// User privacy preferences — separate object so only views that read a
    /// privacy toggle re-render when it changes, not the entire view hierarchy.
    @State private var privacyManager = PrivacyManager()

    /// Session call counter and cost estimator.
    /// Reset every time the app returns to foreground (each usage session starts fresh).
    @State private var rateLimiter = RateLimiter()

    /// Per-tool-category consent decisions, persisted across launches.
    /// Injected into the environment so ReActEngine tools and ConsentGateView
    /// can both read and write the same shared state.
    @State private var consentManager = ConsentManager()

    /// Metadata-only log of outbound API requests for the Network Transparency inspector.
    /// Exposed as a singleton (NetworkLogger.shared) so ClaudeAPIEngine and ReActEngine
    /// can log without receiving SwiftUI environment values.
    @State private var networkLogger = NetworkLogger()

    /// scenePhase is an environment value SwiftUI provides automatically.
    /// It tells us when the app transitions between foreground/background/inactive.
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(agentViewModel)
                .environment(privacyManager)
                .environment(rateLimiter)
                .environment(consentManager)
                .environment(networkLogger)
        }
        // Monitor scene lifecycle:
        //   background → set isInBackground flag (triggers auto-delete-log in ContentView)
        //   active     → reset rate limiter (each foreground session starts fresh)
        // Done at the App level because scene transitions fire here before any View's onChange.
        .onChange(of: scenePhase) { _, phase in
            agentViewModel.isInBackground = (phase == .background)
            if phase == .active {
                rateLimiter.reset()
            }
        }
    }
}

// MARK: - Root View

/// Thin wrapper that injects the shared ViewModel into the hierarchy
/// and registers the singleton reference for App Intents use.
private struct RootView: View {
    @Environment(AgentViewModel.self) private var agentViewModel
    @Environment(NetworkLogger.self) private var networkLogger
    @Environment(PrivacyManager.self) private var privacyManager

    var body: some View {
        ContentView()
            .onAppear {
                // Bridge: expose shared references to layers that cannot receive
                // SwiftUI environment values (App Intents, plain engine structs).
                AgentViewModel.shared = agentViewModel
                NetworkLogger.shared  = networkLogger
            }
            // Keep the logger's isEnabled flag in sync with the Privacy setting.
            // Using onChange here (rather than a computed property on NetworkLogger)
            // keeps NetworkLogger free of any PrivacyManager dependency.
            .onChange(of: privacyManager.isNetworkInspectorEnabled, initial: true) { _, enabled in
                networkLogger.isEnabled = enabled
            }
    }
}
