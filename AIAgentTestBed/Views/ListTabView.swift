//
//  ListTabView.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import SwiftUI

// MARK: - Mock Item Model

struct MockItem: Identifiable, Hashable {
    let id: String
    let name: String
    let category: String
    let quantity: Int
}

// MARK: - List Tab View

struct ListTabView: View {

    @Environment(AgentViewModel.self) private var vm
    @State private var navigationPath = NavigationPath()

    // MARK: - Mock Data

    private let mockItems: [MockItem] = [
        MockItem(id: "1",  name: "Nike Air Max 90",       category: "Footwear",    quantity: 24),
        MockItem(id: "2",  name: "Adidas Ultraboost 22",  category: "Footwear",    quantity: 12),
        MockItem(id: "3",  name: "Levi's 501 Jeans",      category: "Clothing",    quantity: 50),
        MockItem(id: "4",  name: "Apple AirPods Pro",     category: "Electronics", quantity: 8),
        MockItem(id: "5",  name: "Ray-Ban Aviator",       category: "Accessories", quantity: 15),
        MockItem(id: "6",  name: "Samsung Galaxy Watch",  category: "Electronics", quantity: 6),
        MockItem(id: "7",  name: "Puma RS-X Sneakers",    category: "Footwear",    quantity: 30),
        MockItem(id: "8",  name: "H&M Crew Neck Sweater", category: "Clothing",    quantity: 45),
        MockItem(id: "9",  name: "Fossil Gen 6 Watch",    category: "Accessories", quantity: 9),
        MockItem(id: "10", name: "New Balance 574",       category: "Footwear",    quantity: 18),
        MockItem(id: "11",  name: "Nike classic Low",       category: "Footwear",    quantity: 20)
    ]

    private var filteredItems: [MockItem] {
        guard let keyword = vm.filterKeyword, !keyword.isEmpty else { return mockItems }
        return mockItems.filter {
            $0.name.localizedCaseInsensitiveContains(keyword) ||
            $0.category.localizedCaseInsensitiveContains(keyword)
        }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            Group {
                if filteredItems.isEmpty {
                    emptyState
                } else {
                    List(filteredItems) { item in
                        NavigationLink(value: item) {
                            itemRow(item)
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Items")
            .navigationDestination(for: MockItem.self) { item in
                DetailView(item: item)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if vm.filterKeyword != nil {
                        Button("Clear Filter") { vm.filterKeyword = nil }
                            .font(.caption)
                    }
                }
            }
            .safeAreaInset(edge: .top) {
                if let keyword = vm.filterKeyword {
                    filterBanner(keyword: keyword)
                }
            }
        }
        // Agent-driven detail navigation
        .onChange(of: vm.detailItemName) { _, name in
            guard let name else { return }
            // Try exact match first, then partial first-word match
            let match = mockItems.first { $0.name.localizedCaseInsensitiveContains(name) }
                ?? mockItems.first { item in
                    name.components(separatedBy: " ").first.map {
                        item.name.localizedCaseInsensitiveContains($0)
                    } ?? false
                }
            if let item = match {
                navigationPath.append(item)
            }
            vm.detailItemName = nil
        }
        // Bottom padding so list rows aren't hidden behind the console
        .safeAreaInset(edge: .bottom) {
            Color.clear.frame(height: 160)
        }
    }

    // MARK: - Item Row

    private func itemRow(_ item: MockItem) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8)
                .fill(categoryColor(item.category).opacity(0.15))
                .frame(width: 44, height: 44)
                .overlay {
                    Text(item.name.prefix(1))
                        .font(.headline)
                        .foregroundStyle(categoryColor(item.category))
                }

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.subheadline).bold()
                    .lineLimit(1)
                Text(item.category)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text("\(item.quantity)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    // MARK: - Filter Banner

    private func filterBanner(keyword: String) -> some View {
        HStack {
            Image(systemName: "line.3.horizontal.decrease.circle.fill")
                .foregroundStyle(.blue)
            Text("Filtering: \"\(keyword)\"")
                .font(.caption).bold()
            Spacer()
            Button("Clear") { vm.filterKeyword = nil }
                .font(.caption)
                .buttonStyle(.plain)
                .foregroundStyle(.blue)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.blue.opacity(0.08))
        .overlay(alignment: .bottom) { Divider() }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "tray")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("No items match \"\(vm.filterKeyword ?? "")\"")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Clear Filter") { vm.filterKeyword = nil }
                .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Helpers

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
    ListTabView()
        .environment(AgentViewModel())
}
