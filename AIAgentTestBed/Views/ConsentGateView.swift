//
//  ConsentGateView.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import SwiftUI

/// Modal sheet presented when ReActEngine throws `consentRequired` for a tool category.
///
/// The user sees: what data the tool accesses + why the agent needs it.
/// They then choose Allow or Don't Allow. Their decision is persisted by ConsentManager
/// so this sheet is never shown again for that category (unless reset from Privacy tab).
///
/// Swipe-to-dismiss is allowed — it calls `vm.dismissConsentGate()`, which leaves
/// the category as `.notAsked`, so the gate will reappear on the next attempt.
struct ConsentGateView: View {

    let category: ToolCategory

    @Environment(AgentViewModel.self)  private var vm
    @Environment(ConsentManager.self)  private var consentManager

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {

                    // MARK: - Icon
                    Image(systemName: category.systemImage)
                        .font(.system(size: 64, weight: .light))
                        .foregroundStyle(.orange)
                        .padding(.top, 32)
                        .padding(.bottom, 4)

                    // MARK: - Title
                    VStack(spacing: 6) {
                        Text("Permission Required")
                            .font(.title2.bold())
                        Text("The ReAct agent wants to use \"\(category.rawValue)\"")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal)

                    // MARK: - Info Cards
                    VStack(spacing: 10) {
                        infoCard(
                            label: "What it accesses",
                            text:  category.dataAccessDescription,
                            icon:  "lock.doc"
                        )
                        infoCard(
                            label: "Why the agent needs it",
                            text:  category.agentUseDescription,
                            icon:  "brain"
                        )
                        infoCard(
                            label: "You can reset this decision anytime",
                            text:  "Open the Privacy tab → Tool Consent → Reset \(category.rawValue).",
                            icon:  "arrow.counterclockwise.circle"
                        )
                    }
                    .padding(.horizontal)

                    Spacer(minLength: 24)

                    // MARK: - Action Buttons
                    VStack(spacing: 10) {
                        Button {
                            vm.grantConsent(for: category, consentManager: consentManager)
                        } label: {
                            Label("Allow \(category.rawValue)", systemImage: "checkmark.shield.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.green)
                        .controlSize(.large)

                        Button {
                            vm.denyConsent(for: category, consentManager: consentManager)
                        } label: {
                            Label("Don't Allow", systemImage: "xmark.shield")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(.secondary)
                        .controlSize(.large)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 40)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { vm.dismissConsentGate() }
                }
            }
        }
    }

    // MARK: - Helper

    private func infoCard(label: String, text: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .font(.body)
                .frame(width: 20)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                Text(label)
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Text(text)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
        .padding()
        .background(Color(.systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

#Preview {
    ConsentGateView(category: .webFetch)
        .environment(AgentViewModel())
        .environment(ConsentManager())
}
