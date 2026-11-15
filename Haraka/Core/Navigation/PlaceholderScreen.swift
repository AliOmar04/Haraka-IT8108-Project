import SwiftUI

/// Stand-in for a screen that hasn't been built yet. Shows which screen, feature and owner it
/// belongs to, plus a "Push test detail" link that proves each tab keeps its own navigation stack.
/// Developer-facing details use `Text(verbatim:)` so they stay out of the String Catalog.
struct PlaceholderScreen: View {
    let title: LocalizedStringResource
    var screen: String? = nil
    var feature: String? = nil
    var owner: String? = nil
    /// Shows the DEBUG-only "Switch role" button (on each role's Profile / Settings tab).
    var showsSwitchRole = false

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

                NavigationLink {
                    PlaceholderDetailView()
                } label: {
                    HarakaCard {
                        HStack {
                            Text(verbatim: "Push test detail")
                                .font(.haraka.headline)
                                .foregroundStyle(.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.forward")
                                .foregroundStyle(.textSecondary)
                                .accessibilityHidden(true)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("placeholder.pushDetail")

                #if DEBUG
                if showsSwitchRole {
                    SwitchRoleButton()
                }
                #endif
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

/// Destination of "Push test detail". If it is still shown after switching tabs and back,
/// the tab's navigation stack was preserved.
private struct PlaceholderDetailView: View {
    var body: some View {
        Text(verbatim: "Test detail — pushed onto this tab's own navigation stack.")
            .font(.haraka.body)
            .foregroundStyle(.textSecondary)
            .padding(Spacing.screenMargin)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.appBackground)
            .navigationTitle(Text(verbatim: "Test detail"))
            .accessibilityIdentifier("placeholder.detail")
    }
}

#Preview("PlaceholderScreen") {
    NavigationStack {
        PlaceholderScreen(title: "Clients", screen: "13.1 Coach Dashboard", feature: "F13", owner: "Tariq")
    }
    .environment(AppState())
}
