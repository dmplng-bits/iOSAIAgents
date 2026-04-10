//
//  PrivacyDashboardView.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import SwiftUI

/// The Privacy tab — a single dashboard where the user controls all privacy settings.
///
/// Sections:
///   1. Privacy Mode       — global toggle to block all cloud engines
///   2. Tool Consent       — per-category grant/deny/reset
///   3. PII Detection      — toggle the pre-send warning
///   4. Activity Logging   — toggle logging + auto-delete on background
///   5. Network Inspector  — toggle capture + launch NetworkTransparencyView
///   6. Session Usage      — live call count, token totals, estimated cost
///   7. Data Destinations  — which engine sends data where
struct PrivacyDashboardView: View {

    @Environment(AgentViewModel.self)  private var vm
    @Environment(PrivacyManager.self)  private var privacy
    @Environment(RateLimiter.self)     private var rateLimiter
    @Environment(ConsentManager.self)  private var consentManager
    @Environment(NetworkLogger.self)   private var networkLogger

    @State private var showNetworkLog = false

    var body: some View {
        @Bindable var privacy = privacy

        NavigationStack {
            Form {
                privacyModeSection(privacy: $privacy)
                toolConsentSection
                piiSection(privacy: $privacy)
                loggingSection(privacy: $privacy)
                networkInspectorSection(privacy: $privacy)
                usageSection
                dataDestinationsSection
            }
            .navigationTitle("Privacy")
            .sheet(isPresented: $showNetworkLog) {
                NetworkTransparencyView()
            }
            // Spacer row so the console overlay doesn't hide the last section
            .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 100) }
        }
    }

    // MARK: - Privacy Mode

    private func privacyModeSection(privacy: Bindable<PrivacyManager>) -> some View {
        Section {
            Toggle(isOn: privacy.isPrivacyModeEnabled) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Privacy Mode")
                            .font(.body)
                        Text("Blocks Claude API and ReAct Agent")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "shield.fill")
                        .foregroundStyle(privacy.wrappedValue.isPrivacyModeEnabled ? .green : .secondary)
                }
            }
            .tint(.green)
        } footer: {
            Text("When on, only on-device engines (Keyword, Core ML, Apple Intelligence) are allowed. All Anthropic API calls are blocked regardless of other settings.")
        }
    }

    // MARK: - Tool Consent

    private var toolConsentSection: some View {
        Section {
            ForEach(ToolCategory.allCases, id: \.self) { category in
                HStack(spacing: 12) {
                    Image(systemName: category.systemImage)
                        .foregroundStyle(.secondary)
                        .frame(width: 22)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(category.rawValue)
                        Text(consentStatusLabel(for: category))
                            .font(.caption)
                            .foregroundStyle(consentStatusColor(for: category))
                    }

                    Spacer()

                    if consentManager.status(for: category) != .notAsked {
                        Button("Reset") {
                            consentManager.reset(category)
                        }
                        .font(.caption)
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
            }

            Button("Reset All Permissions", role: .destructive) {
                consentManager.resetAll()
            }
            .disabled(ToolCategory.allCases.allSatisfy {
                consentManager.status(for: $0) == .notAsked
            })
        } header: {
            Text("Tool Consent")
        } footer: {
            Text("The ReAct Agent asks permission before using each category. Denied categories fail immediately without re-prompting.")
        }
    }

    // MARK: - PII Detection

    private func piiSection(privacy: Bindable<PrivacyManager>) -> some View {
        Section {
            Toggle(isOn: privacy.warnOnPIIDetected) {
                Label("Warn Before Sending PII", systemImage: "person.crop.circle.badge.exclamationmark")
            }
        } header: {
            Text("PII Detection")
        } footer: {
            Text("Scans commands for emails, phone numbers, SSNs, credit card numbers, and IP addresses before they are sent to cloud engines. You can still choose to send after the warning.")
        }
    }

    // MARK: - Activity Logging

    private func loggingSection(privacy: Bindable<PrivacyManager>) -> some View {
        Section {
            Toggle(isOn: privacy.isActivityLoggingEnabled) {
                Label("Log Activity", systemImage: "list.bullet.clipboard")
            }

            Toggle(isOn: privacy.autoDeleteLogOnBackground) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Auto-Delete on Background")
                        Text("Wipes the log when you leave the app")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "trash.slash")
                }
            }
            .disabled(!privacy.wrappedValue.isActivityLoggingEnabled)

            if !vm.log.isEmpty {
                Button("Clear Log Now", role: .destructive) {
                    vm.clearLog()
                }
            }
        } header: {
            Text("Activity Logging")
        } footer: {
            Text("When logging is off, commands still work but nothing is saved to the Activity Log. Entries: \(vm.log.count).")
        }
    }

    // MARK: - Network Inspector

    private func networkInspectorSection(privacy: Bindable<PrivacyManager>) -> some View {
        Section {
            Toggle(isOn: privacy.isNetworkInspectorEnabled) {
                Label("Capture Network Requests", systemImage: "antenna.radiowaves.left.and.right")
            }

            Button {
                showNetworkLog = true
            } label: {
                HStack {
                    Label("View Network Log", systemImage: "list.bullet.rectangle")
                    Spacer()
                    if networkLogger.entries.isEmpty {
                        Text("Empty")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    } else {
                        Text("\(networkLogger.entries.count)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .foregroundStyle(.primary)
        } header: {
            Text("Network Inspector")
        } footer: {
            Text("Logs metadata only (URL, response size, latency). Request and response bodies are never captured.")
        }
    }

    // MARK: - Session Usage

    private var usageSection: some View {
        Section {
            usageRow("Cloud Calls This Session", value: "\(rateLimiter.cloudCallCount)")
            usageRow("Input Tokens",  value: "\(rateLimiter.sessionInputTokens)")
            usageRow("Output Tokens", value: "\(rateLimiter.sessionOutputTokens)")
            usageRow("Estimated Cost",
                     value: rateLimiter.sessionInputTokens + rateLimiter.sessionOutputTokens > 0
                         ? String(format: "$%.5f", rateLimiter.estimatedCostUSD)
                         : rateLimiter.cloudCallCount > 0
                             ? String(format: "~$%.4f", rateLimiter.estimatedCostUSD)
                             : "—")
        } header: {
            Text("Session Usage")
        } footer: {
            Text("Resets each time you bring the app to the foreground. Cost is estimated using Haiku pricing ($0.25/M input · $1.25/M output). Actual charges appear on your Anthropic account.")
        }
    }

    // MARK: - Data Destinations

    private var dataDestinationsSection: some View {
        Section {
            ForEach(AIModelOption.allCases) { option in
                HStack(spacing: 10) {
                    Image(systemName: option.systemImage)
                        .foregroundStyle(option.requiresNetwork ? .orange : (option == .foundationModels ? .blue : .green))
                        .frame(width: 22)

                    Text(option.rawValue)
                        .font(.body)

                    Spacer()

                    Text(option.dataDestination)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Data Destinations")
        } footer: {
            Text("On-Device engines never leave your device. Cloud engines send your command to Anthropic's servers.")
        }
    }

    // MARK: - Helpers

    private func usageRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.secondary)
        }
    }

    private func consentStatusLabel(for category: ToolCategory) -> String {
        switch consentManager.status(for: category) {
        case .notAsked: return "Not yet asked"
        case .granted:  return "Allowed"
        case .denied:   return "Denied"
        }
    }

    private func consentStatusColor(for category: ToolCategory) -> Color {
        switch consentManager.status(for: category) {
        case .notAsked: return .secondary
        case .granted:  return .green
        case .denied:   return .red
        }
    }
}

#Preview {
    PrivacyDashboardView()
        .environment(AgentViewModel())
        .environment(PrivacyManager())
        .environment(RateLimiter())
        .environment(ConsentManager())
        .environment(NetworkLogger())
}
