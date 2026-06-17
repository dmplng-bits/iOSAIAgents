//
//  SettingsTabView.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import SwiftUI

struct SettingsTabView: View {

    @Environment(AgentViewModel.self) private var vm

    // Draft state — lives only in this view. The raw key string never enters AgentViewModel
    // as a live property; it only touches Keychain when the user taps Save.
    @State private var draftKey: String = ""
    @State private var showDraftKey: Bool = false
    @State private var showDeleteConfirm: Bool = false

    var body: some View {
        @Bindable var vm = vm

        NavigationStack {
            Form {
                // MARK: - Active Model
                // ModelPickerView replaces the plain Picker with rich, color-coded rows
                // showing each engine's privacy tier, description, and selection checkmark.
                Section {
                    ModelPickerView(selection: Binding(
                        get: { vm.selectedModel },
                        set: { vm.selectedModel = $0 }
                    ))
                } header: {
                    Text("AI Backend")
                } footer: {
                    Text(activeModelFooter)
                }

                // MARK: - Claude API Key
                Section {
                    // Current status badge (does NOT read the key — existence-check only)
                    HStack(spacing: 8) {
                        Image(systemName: vm.claudeAPIKeyIsStored ? "lock.fill" : "lock.open")
                            .foregroundStyle(vm.claudeAPIKeyIsStored ? .green : .secondary)
                        Text(vm.claudeAPIKeyIsStored ? "Key saved in Keychain" : "No key stored")
                            .foregroundStyle(vm.claudeAPIKeyIsStored ? .green : .secondary)
                        Spacer()
                        if vm.claudeAPIKeyIsStored {
                            Button("Delete", role: .destructive) {
                                showDeleteConfirm = true
                            }
                            .font(.subheadline)
                            .confirmationDialog(
                                "Delete API Key?",
                                isPresented: $showDeleteConfirm,
                                titleVisibility: .visible
                            ) {
                                Button("Delete Key", role: .destructive) { vm.deleteAPIKey() }
                                Button("Cancel", role: .cancel) { }
                            } message: {
                                Text("The key will be removed from the Keychain. Claude engine will stop working until you save a new key.")
                            }
                        }
                    }
                    .font(.subheadline)

                    // Entry field — bound to local draft, NOT to Keychain directly
                    HStack {
                        Group {
                            if showDraftKey {
                                TextField("sk-ant-api03-...", text: $draftKey)
                            } else {
                                SecureField("sk-ant-api03-...", text: $draftKey)
                            }
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))

                        Button {
                            showDraftKey.toggle()
                        } label: {
                            Image(systemName: showDraftKey ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    // Save button — only action that writes to Keychain
                    Button {
                        vm.saveAPIKey(draftKey)
                        if vm.apiKeySaveError == nil {
                            // Clear the draft on success so the key doesn't linger in memory
                            draftKey = ""
                            showDraftKey = false
                        }
                    } label: {
                        Label(
                            vm.claudeAPIKeyIsStored ? "Replace Saved Key" : "Save Key to Keychain",
                            systemImage: "lock.doc"
                        )
                    }
                    .disabled(draftKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    // Inline error — shown only when saveAPIKey detected a problem
                    if let error = vm.apiKeySaveError {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                } header: {
                    Text("Claude API Key")
                } footer: {
                    Text("Get your free key at console.anthropic.com. The key is encrypted in the iOS Keychain and never stored in plaintext. It is not included in device backups.")
                }

                // MARK: - iOS 26 Notice
                if #unavailable(iOS 26) {
                    Section {
                        Label(
                            "Apple Intelligence requires iOS 26+. It falls back to Keyword Matcher on this OS.",
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                    } header: {
                        Text("Apple Intelligence")
                    }
                }

                // MARK: - Activity Log Actions
                Section {
                    Button(role: .destructive) {
                        vm.clearLog()
                    } label: {
                        Label("Clear Activity Log", systemImage: "trash")
                    }
                    .disabled(vm.log.isEmpty)
                } header: {
                    Text("Activity Log")
                } footer: {
                    Text("\(vm.log.count) entr\(vm.log.count == 1 ? "y" : "ies")")
                }

                // MARK: - About
                Section {
                    aboutRow("Architecture",      value: "MVVM (@Observable)")
                    aboutRow("iOS Target",         value: "iOS 17.0+")
                    aboutRow("Foundation Models",  value: "iOS 26+ (simulated)")
                    aboutRow("Claude Model",       value: "claude-haiku-4-5")
                    aboutRow("App Intents",        value: "2 intents, 3 shortcuts")
                } header: {
                    Text("About")
                }

                // Spacer for console
                Section { Color.clear.frame(height: 100).listRowBackground(Color.clear) }
            }
            .navigationTitle("Settings")
        }
    }

    // MARK: - Helpers

    private var activeModelFooter: String {
        switch vm.selectedModel {
        case .keyword:
            return "Regex/keyword matching. No internet or special hardware required."
        case .coreML:
            return "Stub mirroring Core ML MLTextClassifier. Swap in a trained .mlmodel to activate real inference."
        case .foundationModels:
            if #available(iOS 26, *) {
                return "Uses Apple on-device LanguageModelSession. Requires the Foundation Models entitlement."
            } else {
                return "Requires iOS 26+. Falls back to Keyword Matcher on this device."
            }
        case .privateCloudCompute:
            if #available(iOS 26.4, *) {
                return "Apple's server model over Private Cloud Compute. 32K context, no API key, free, end-to-end private."
            } else {
                return "Requires iOS 26.4+. Falls back to Keyword Matcher on this device."
            }
        case .gemmaOnDevice:
            return "Gemma 4 E2B running locally via MediaPipe. Conversational and fully offline. Requires the bundled .task model."
        case .claudeAPI:
            return "Calls Anthropic REST API. Requires API key above. Uses claude-haiku-4-5 for low cost."
        case .reactAgent:
            return "ReAct loop: Claude reasons step-by-step and calls Web Fetch, Navigation, and Shortcut tools. Each tool use is a separate API call. Requires API key. See Privacy tab for tool consent controls."
        }
    }

    private func aboutRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .font(.subheadline)
        }
    }
}

#Preview {
    SettingsTabView()
        .environment(AgentViewModel())
}
