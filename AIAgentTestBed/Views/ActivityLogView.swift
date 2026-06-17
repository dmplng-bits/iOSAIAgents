//
//  ActivityLogView.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import SwiftUI

struct ActivityLogView: View {

    @Environment(AgentViewModel.self) private var vm
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if vm.log.isEmpty {
                    emptyState
                } else {
                    List(vm.log) { entry in
                        logEntryRow(entry)
                            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Activity Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if !vm.log.isEmpty {
                        Button(role: .destructive) {
                            vm.clearLog()
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
        }
    }

    // MARK: - Log Entry Row

    private func logEntryRow(_ entry: AgentLogEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            // Header: model badge + timestamp + latency + success icon
            HStack(spacing: 6) {
                Text(entry.model.shortLabel)
                    .font(.caption2).bold()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(modelColor(entry.model).opacity(0.15))
                    .foregroundStyle(modelColor(entry.model))
                    .clipShape(Capsule())

                Text(entry.formattedTime)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)

                Spacer()

                Text("\(entry.latencyMs)ms")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)

                Image(systemName: entry.isSuccess ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(entry.isSuccess ? .green : .red)
            }

            // Input command
            HStack(spacing: 4) {
                Image(systemName: "text.bubble")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(entry.input)
                    .font(.caption)
                    .lineLimit(2)
            }

            // Parsed output
            HStack(spacing: 4) {
                Image(systemName: "arrow.right.circle")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(entry.output.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            // Token usage + tool call count (only for cloud engine entries)
            if entry.tokenUsage != nil || entry.toolCallCount > 0 {
                HStack(spacing: 8) {
                    if let summary = entry.tokenSummary {
                        Label(summary, systemImage: "bolt.horizontal")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }
                    if entry.toolCallCount > 0 {
                        Label("\(entry.toolCallCount) tool\(entry.toolCallCount == 1 ? "" : "s")",
                              systemImage: "wrench.and.screwdriver")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "list.bullet.clipboard")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("No commands yet")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text("Type a command in the console to see it logged here.")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Helpers

    private func modelColor(_ model: AIModelOption) -> Color {
        switch model {
        case .keyword:            return .gray
        case .coreML:             return .blue
        case .foundationModels:   return .purple
        case .privateCloudCompute: return .indigo
        case .gemmaOnDevice:      return .teal
        case .claudeAPI:          return .orange
        case .reactAgent:         return .red
        }
    }
}

#Preview {
    ActivityLogView()
        .environment(AgentViewModel())
}
