import SwiftUI

/// Stand-in for a screen that hasn't been built yet. Shows which screen, feature and owner it
/// belongs to.
/// Developer-facing details use `Text(verbatim:)` so they stay out of the String Catalog.
struct PlaceholderScreen: View {
    let title: LocalizedStringResource
    var screen: String? = nil
    var feature: String? = nil
    var owner: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                HarakaCard {
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        infoRow("Screen", screen ?? "Not specified in the Design Document")
                        infoRow("Feature", feature ?? "—")
                        infoRow("Owner", owner ?? "—")
                    }
                }
            }
            .padding(.horizontal, Spacing.screenMargin)
            .padding(.vertical, Spacing.small)
        }
        .background(.appBackground)
        .navigationTitle(Text(title))
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            Text(verbatim: label)
                .font(.haraka.subheadline)
                .foregroundStyle(.textSecondary)
            Spacer()
            Text(verbatim: value)
                .font(.haraka.subheadline)
                .foregroundStyle(.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }
}

#Preview("PlaceholderScreen") {
    NavigationStack {
        PlaceholderScreen(title: "Clients", screen: "13.1 Coach Dashboard", feature: "F13", owner: "Tariq")
    }
    .environment(AppState())
}
