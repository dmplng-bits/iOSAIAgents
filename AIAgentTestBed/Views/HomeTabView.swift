//
//  HomeTabView.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import SwiftUI

struct HomeTabView: View {

    @Environment(AgentViewModel.self) private var vm

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    heroCard
                    Text("Available AI Backends")
                        .font(.headline)
                        .padding(.horizontal)
                    VStack(spacing: 12) {
                        ForEach(AIModelOption.allCases) { option in
                            engineCard(option)
                        }
                    }
                    .padding(.horizontal)
                    usageCard
                    // Reserved space so the Example Commands card scrolls clear of
                    // the persistent AgentConsoleView overlay at the bottom.
                    Spacer().frame(height: 240)
                }
                .padding(.vertical)
            }
            .navigationTitle("AIAgentTestbed")
        }
    }

    // MARK: - Hero Card

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "brain.head.profile")
                    .font(.system(size: 40))
                    .foregroundStyle(.blue)
                Spacer()
                Text("v1.0")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            Text("AI Agent Testbed")
                .font(.title2).bold()
            Text("Type natural language commands in the console below. Watch different AI backends parse them into navigation actions.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemGray6))
        )
        .padding(.horizontal)
    }

    // MARK: - Engine Card

    private func engineCard(_ option: AIModelOption) -> some View {
        HStack(spacing: 12) {
            Image(systemName: option.systemImage)
                .font(.system(size: 22))
                .foregroundStyle(option == vm.selectedModel ? .white : .blue)
                .frame(width: 44, height: 44)
                .background(option == vm.selectedModel ? Color.blue : Color.blue.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(option.rawValue)
                        .font(.subheadline).bold()
                    if option.requiresiOS26 {
                        Text("iOS 26+")
                            .font(.caption2)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.15))
                            .foregroundStyle(.orange)
                            .clipShape(Capsule())
                    }
                    if option.requiresAPIKey {
                        Text("API Key")
                            .font(.caption2)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.purple.opacity(0.15))
                            .foregroundStyle(.purple)
                            .clipShape(Capsule())
                    }
                }
                Text(engineDescription(option))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if option == vm.selectedModel {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.blue)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.06), radius: 4, y: 2)
        )
        .onTapGesture { vm.selectedModel = option }
    }

    // MARK: - Usage Card

    private var usageCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Example Commands", systemImage: "lightbulb.fill")
                .font(.headline)
                .foregroundStyle(.yellow)

            let examples = [
                "go home",
                "show me the list",
                "open item Nike Air Max",
                "filter by red shoes",
                "navigate to settings",
                "say hello world",
            ]

            ForEach(examples, id: \.self) { example in
                HStack(spacing: 8) {
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text("\"\(example)\"")
                        .font(.caption)
                        .monospaced()
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.yellow.opacity(0.08))
        )
        .padding(.horizontal)
    }

    // MARK: - Helpers

    private func engineDescription(_ option: AIModelOption) -> String {
        switch option {
        case .keyword:
            return "Regex/keyword matching. Zero deps. Always works. Great baseline."
        case .coreML:
            return "Scaffold for Core ML MLTextClassifier. Swap in a trained .mlmodel."
        case .foundationModels:
            return "Apple LanguageModelSession on-device LLM. Requires iOS 26 + entitlement."
        case .privateCloudCompute:
            return "Apple's server model over Private Cloud Compute. 32K context, no API key, free, end-to-end private. Requires iOS 26.4."
        case .gemmaOnDevice:
            return "Gemma 4 E2B running locally via MediaPipe. Conversational, fully offline."
        case .claudeAPI:
            return "REST call to Anthropic /v1/messages. Requires API key in Settings."
        case .reactAgent:
            return "ReAct loop: Claude reasons, calls tools (web fetch, navigation, shortcuts), and iterates up to 10 times."
        }
    }
}

#Preview {
    HomeTabView()
        .environment(AgentViewModel())
}
