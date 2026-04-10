//
//  DetailView.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import SwiftUI

/// Generic detail view — shown when the agent navigates to `.detail(name)`.
struct DetailView: View {

    let item: MockItem

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {

                // Hero placeholder
                RoundedRectangle(cornerRadius: 16)
                    .fill(categoryColor(item.category).opacity(0.15))
                    .frame(height: 200)
                    .overlay {
                        VStack(spacing: 8) {
                            Text(item.name.prefix(1))
                                .font(.system(size: 72, weight: .bold))
                                .foregroundStyle(categoryColor(item.category))
                            Text(item.category)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal)

                // Detail rows
                VStack(alignment: .leading, spacing: 16) {
                    infoRow("Item Name", value: item.name)
                    infoRow("Category",  value: item.category)
                    infoRow("Quantity",  value: "\(item.quantity) units")
                    infoRow("Item ID",   value: item.id)
                    infoRow("Status",    value: item.quantity > 0 ? "In Stock" : "Out of Stock")
                }
                .padding(.horizontal)

                // Agent navigation badge
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.turn.up.right.circle.fill")
                        .foregroundStyle(.blue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Navigated by Agent")
                            .font(.caption).bold()
                            .foregroundStyle(.blue)
                        Text("This view was opened by the AI agent parsing your natural language command.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.blue.opacity(0.06))
                )
                .padding(.horizontal)

                // Bottom padding for console
                Spacer().frame(height: 160)
            }
            .padding(.top)
        }
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.large)
    }

    // MARK: - Row Helper

    private func infoRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 100, alignment: .leading)
            Text(value)
                .font(.subheadline).bold()
            Spacer()
        }
        .padding(.vertical, 4)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func categoryColor(_ category: String) -> Color {
        switch category {
        case "Footwear":    return .blue
        case "Clothing":    return .green
        case "Electronics": return .purple
        case "Accessories": return .orange
        default:            return .gray
        }
    }
}

#Preview {
    NavigationStack {
        DetailView(item: MockItem(id: "1", name: "Nike Air Max 90", category: "Footwear", quantity: 24))
    }
}
