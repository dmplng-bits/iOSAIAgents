//
//  ContentView.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import SwiftUI

struct ContentView: View {

    @Environment(AgentViewModel.self)  private var vm
    @Environment(PrivacyManager.self)  private var privacy
    @Environment(ConsentManager.self)  private var consentManager

    var body: some View {
        @Bindable var vm = vm

        ZStack(alignment: .bottom) {
            // MARK: - Tab View (iOS 17-compatible syntax)
            TabView(selection: $vm.selectedTab) {
                HomeTabView()
                    .tabItem { Label("Home", systemImage: "house.fill") }
                    .tag(AppTab.home)

                ListTabView()
                    .tabItem { Label("List", systemImage: "list.bullet") }
                    .tag(AppTab.list)

                PrivacyDashboardView()
                    .tabItem { Label("Privacy", systemImage: "shield.fill") }
                    .tag(AppTab.privacy)

                SettingsTabView()
                    .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                    .tag(AppTab.settings)
            }
            .tint(.accentColor)

            // MARK: - Agent Console Overlay
            // Persistent bottom console — always visible regardless of active tab.
            AgentConsoleView()
                .padding(.horizontal, 12)
                // Lift above the system tab bar (~83pt on most iPhones)
                .padding(.bottom, 90)
        }
        // MARK: - Alert Handler
        .alert(
            vm.alertTitle,
            isPresented: Binding(
                get: { vm.presentedAlert != nil },
                set: { if !$0 { vm.dismissAlert() } }
            ),
            presenting: vm.presentedAlert
        ) { _ in
            Button("OK", role: .cancel) { vm.dismissAlert() }
        } message: { alert in
            Text(alert.message)
        }
        // MARK: - Navigation via AgentViewModel
        .onChange(of: vm.pendingNavigation) { _, target in
            guard let target else { return }
            vm.applyNavigation(target)
        }
        // MARK: - Auto-Delete Log on Background
        // When the user enables this preference, the activity log is wiped every time
        // the app moves to background — prevents history appearing on an unlocked device.
        .onChange(of: vm.isInBackground) { _, inBackground in
            if inBackground && privacy.autoDeleteLogOnBackground {
                vm.clearLog()
            }
        }
        // MARK: - Consent Gate Sheet
        // Presented automatically when ReActEngine throws .consentRequired.
        // Swipe-to-dismiss calls vm.dismissConsentGate() via the binding setter,
        // leaving the category as .notAsked so the gate reappears next time.
        .sheet(isPresented: Binding(
            get: { vm.pendingConsentCategory != nil },
            set: { if !$0 { vm.dismissConsentGate() } }
        )) {
            if let category = vm.pendingConsentCategory {
                ConsentGateView(category: category)
            }
        }
    }
}

// MARK: - Preview

#Preview {
    ContentView()
        .environment(AgentViewModel())
        .environment(PrivacyManager())
        .environment(RateLimiter())
        .environment(ConsentManager())
        .environment(NetworkLogger())
}
