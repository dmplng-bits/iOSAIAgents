//
//  ModelPickerView.swift
//  AIAgentTestbed
//
//  Created by Preet Singh on 2026-03-01.
//

import SwiftUI

/// Replaces the plain Picker in SettingsTabView with rich, information-dense model cards.
///
/// Each row shows the model's icon, full name, a color-coded privacy badge,
/// and a one-line capability description. Tapping a row selects it.
///
/// Designed to sit inside a SwiftUI `Form` Section — it emits plain `Button` rows
/// that adopt the Form's default row styling automatically.
struct ModelPickerView: View {

    @Binding var selection: AIModelOption

    var body: some View {
        ForEach(AIModelOption.allCases) { option in
            Button {
                selection = option
            } label: {
                modelRow(option)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Row

    private func modelRow(_ option: AIModelOption) -> some View {
        HStack(spacing: 12) {

            // Icon — tinted to match privacy tier color
            Image(systemName: option.systemImage)
                .font(.title3)
                .foregroundStyle(badgeColor(for: option))
                .frame(width: 28)

            // Name + description
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(option.rawValue)
                        .font(.body)
                        .foregroundStyle(.primary)

                    // Privacy badge pill
                    Text(option.privacyBadgeLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(badgeColor(for: option))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(badgeColor(for: option).opacity(0.12))
                        .clipShape(Capsule())
                }

                Text(option.engineDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            // Selection indicator
            if option == selection {
                Image(systemName: "checkmark")
                    .font(.body.bold())
                    .foregroundStyle(Color.accentColor)
            }
        }
        .contentShape(Rectangle())
        .padding(.vertical, 2)
    }

    // MARK: - Badge Color

    /// Color-codes the privacy tier: green = on-device, blue = Apple, orange = cloud.
    private func badgeColor(for option: AIModelOption) -> Color {
        if option.requiresNetwork { return .orange }
        if option == .foundationModels { return .blue }
        return .green
    }
}

#Preview {
    Form {
        Section("AI Backend") {
            ModelPickerView(selection: .constant(.claudeAPI))
        }
    }
}
