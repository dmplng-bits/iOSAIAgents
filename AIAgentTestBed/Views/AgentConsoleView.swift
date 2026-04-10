//
//  AgentConsoleView.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import SwiftUI

/// Persistent bottom console — always visible regardless of active tab.
/// Contains: model picker (segmented), text input, send button, last result, log button.
struct AgentConsoleView: View {

    @Environment(AgentViewModel.self)  private var vm
    @Environment(PrivacyManager.self)  private var privacy
    @Environment(RateLimiter.self)     private var rateLimiter
    @Environment(ConsentManager.self)  private var consentManager
    @State private var showingLog = false
    @FocusState private var isInputFocused: Bool

    var body: some View {
        @Bindable var vm = vm

        VStack(spacing: 0) {
            // Handle bar
            RoundedRectangle(cornerRadius: 2.5)
                .fill(Color(.systemGray4))
                .frame(width: 36, height: 5)
                .padding(.top, 8)
                .padding(.bottom, 4)

            VStack(spacing: 10) {
                modelPickerRow
                inputRow

                // Rate limit warning — soft notice when nearing the session limit.
                // Non-blocking (the call proceeded), just informational.
                if let warning = vm.rateLimitWarning {
                    rateLimitWarningView(warning)
                }

                // PII warning banner — shown when Gate 5 paused the command.
                // Displayed ABOVE the last result so it's the most prominent element.
                if let warning = vm.pendingPIIWarning {
                    piiWarningBanner(warning)
                }

                if let result = vm.lastResult {
                    resultRow(result)
                }

                if let notice = vm.sanitizationNotice {
                    sanitizationNoticeView(notice)
                }

                if let toast = vm.showsiOS26ToastMessage {
                    toastView(toast)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.15), radius: 12, y: -3)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(Color(.separator).opacity(0.3), lineWidth: 0.5)
        )
        .sheet(isPresented: $showingLog) {
            ActivityLogView()
        }
    }

    // MARK: - Model Picker Row

    private var modelPickerRow: some View {
        HStack(spacing: 8) {
            modelMenuButton

            Spacer()

            // Rate badge — visible once the user has made at least one cloud call.
            // Shows call count + estimated cost as a compact pill.
            if rateLimiter.cloudCallCount > 0 {
                Text(rateLimiter.badgeText)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(.systemGray5))
                    .clipShape(Capsule())
            }

            Button {
                showingLog = true
            } label: {
                Image(systemName: "list.bullet.clipboard")
                    .font(.system(size: 17))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("View activity log")
        }
    }

    /// Compact menu button that shows the currently-selected model and pops up a
    /// full list on tap. Replaces the old 5-way segmented control, which was too
    /// cramped to read with the full model names.
    private var modelMenuButton: some View {
        Menu {
            ForEach(AIModelOption.allCases) { option in
                Button {
                    vm.selectedModel = option
                } label: {
                    Label(option.rawValue, systemImage: option.systemImage)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: vm.selectedModel.systemImage)
                    .font(.caption)
                Text(vm.selectedModel.rawValue)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(.systemGray5))
            .clipShape(Capsule())
            .foregroundStyle(.primary)
        }
        .accessibilityLabel("Model picker, currently \(vm.selectedModel.rawValue)")
    }

    // MARK: - Input Row

    private var inputRow: some View {
        HStack(spacing: 8) {
            TextField("Type a command...", text: Binding(
                get: { vm.commandText },
                set: { vm.commandText = $0 }
            ))
            .textFieldStyle(.roundedBorder)
            .focused($isInputFocused)
            .submitLabel(.send)
            .onSubmit { sendCommand() }
            .disabled(vm.isProcessing)

            Button(action: sendCommand) {
                if vm.isProcessing {
                    ProgressView()
                        .frame(width: 24, height: 24)
                } else {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(.blue)
                }
            }
            .buttonStyle(.plain)
            .disabled(vm.isProcessing || vm.commandText.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel("Send command")
        }
    }

    // MARK: - Result Row

    private func resultRow(_ result: AgentAction) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: result.isSuccess ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundStyle(result.isSuccess ? .green : .red)
                    .font(.system(size: 12))

                Text(result.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                Spacer()

                Text(vm.selectedModel.shortLabel)
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(.systemGray5))
                    .clipShape(Capsule())
            }

            // Token micro-label: pull from the most recent log entry so we
            // show the actual counts for the command that produced this result.
            if let latest = vm.log.first, let summary = latest.tokenSummary {
                Text(summary)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 18)
            }
        }
        .padding(.horizontal, 4)
        .animation(.easeInOut, value: result.description)
    }

    // MARK: - Rate Limit Warning

    private func rateLimitWarningView(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "gauge.with.dots.needle.67percent")
                .foregroundStyle(.yellow)
                .font(.caption)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Sanitization Notice

    /// Shown when a command was auto-truncated (not a blocking error — just an FYI).
    /// Auto-dismisses after 4 seconds, same as the iOS 26 toast.
    private func sanitizationNoticeView(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "scissors")
                .foregroundStyle(.orange)
                .font(.caption)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
        .onAppear {
            Task {
                try? await Task.sleep(for: .seconds(4))
                vm.clearSanitizationNotice()
            }
        }
    }

    // MARK: - Toast

    private func toastView(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.caption)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
        .onAppear {
            Task {
                try? await Task.sleep(for: .seconds(4))
                vm.showsiOS26ToastMessage = nil
            }
        }
    }

    // MARK: - PII Warning Banner

    /// Yellow inline banner shown when the PII detector found personal data in the command.
    /// The user must actively choose to send or cancel — we never send silently.
    private func piiWarningBanner(_ warning: PIIWarning) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Summary line
            Label(warning.displaySummary, systemImage: "person.crop.circle.badge.exclamationmark")
                .font(.caption)
                .foregroundStyle(.orange)

            // Redacted previews (up to 3) so the user knows exactly what was detected
            if !warning.redactedPreviews.isEmpty {
                HStack(spacing: 6) {
                    ForEach(warning.redactedPreviews, id: \.self) { preview in
                        Text(preview)
                            .font(.system(.caption2, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.18))
                            .clipShape(Capsule())
                    }
                }
            }

            // Action buttons — equal width, side by side
            HStack(spacing: 8) {
                Button("Cancel") {
                    vm.cancelPIISend()
                }
                .frame(maxWidth: .infinity)
                .buttonStyle(.bordered)
                .tint(.secondary)

                Button("Send Anyway") {
                    Task { await vm.confirmPIISend(privacy: privacy, rateLimiter: rateLimiter, consentManager: consentManager) }
                }
                .frame(maxWidth: .infinity)
                .buttonStyle(.borderedProminent)
                .tint(.orange)
            }
            .font(.caption)
            .controlSize(.small)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.orange.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Color.orange.opacity(0.3), lineWidth: 1)
                )
        )
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .animation(.easeInOut(duration: 0.2), value: warning.id)
    }

    // MARK: - Actions

    private func sendCommand() {
        isInputFocused = false
        Task { await vm.submitCommand(privacy: privacy, rateLimiter: rateLimiter, consentManager: consentManager) }
    }
}

#Preview {
    AgentConsoleView()
        .environment(AgentViewModel())
        .environment(PrivacyManager())
        .environment(RateLimiter())
        .environment(ConsentManager())
        .padding()
}
