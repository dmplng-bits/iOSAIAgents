//
//  NetworkTransparencyView.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import SwiftUI

/// Sheet from PrivacyDashboardView showing every outbound API call made this session.
///
/// Each entry shows metadata only — method, URL, status code, latency, body sizes.
/// No request or response body content is ever displayed (privacy guarantee).
/// Entries are newest-first, matching the Activity Log convention.
struct NetworkTransparencyView: View {

    @Environment(NetworkLogger.self) private var networkLogger

    var body: some View {
        NavigationStack {
            Group {
                if networkLogger.entries.isEmpty {
                    emptyState
                } else {
                    List(networkLogger.entries) { entry in
                        NetworkLogRow(entry: entry)
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Network Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !networkLogger.entries.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Clear", role: .destructive) {
                            networkLogger.clear()
                        }
                        .foregroundStyle(.red)
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    // Entry count badge
                    Text("\(networkLogger.entries.count) request\(networkLogger.entries.count == 1 ? "" : "s")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "antenna.radiowaves.left.and.right.slash")
                .font(.system(size: 48))
                .foregroundStyle(.quaternary)
            Text("No Requests Logged")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text("Send a command using Claude API or ReAct Agent to see network activity here.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Log Row

private struct NetworkLogRow: View {

    let entry: NetworkLogEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {

            // Top row: method badge + URL + status badge
            HStack(spacing: 6) {
                Text(entry.method)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(entry.method == "POST" ? Color.blue : Color.green)
                    .clipShape(RoundedRectangle(cornerRadius: 4))

                Text(entry.displayURL)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer()

                // HTTP status badge (green 2xx, red otherwise)
                Text("\(entry.statusCode)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(entry.isSuccess ? .green : .red)
            }

            // Bottom row: engine name + latency + body sizes + timestamp
            HStack(spacing: 8) {
                Label(entry.engineName, systemImage: "cpu")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer()

                Group {
                    Text("\(entry.latencyMs) ms")
                    Text("↑\(byteLabel(entry.requestBodyBytes))")
                    Text("↓\(byteLabel(entry.responseBodyBytes))")
                }
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.tertiary)

                Text(entry.timestamp, style: .time)
                    .font(.caption2)
                    .foregroundStyle(.quaternary)
            }
        }
        .padding(.vertical, 4)
    }

    private func byteLabel(_ bytes: Int) -> String {
        bytes < 1024 ? "\(bytes)B" : "\(bytes / 1024)KB"
    }
}

#Preview {
    NetworkTransparencyView()
        .environment(NetworkLogger())
}
