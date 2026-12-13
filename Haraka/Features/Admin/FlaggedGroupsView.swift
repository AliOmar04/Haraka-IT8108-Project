import SwiftUI

/// Groups flagged for review, opened from "Action required" on the Admin Overview.
struct FlaggedGroupsView: View {
    @Environment(AdminStore.self) private var store
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                if store.flaggedGroups.isEmpty {
                    ContentUnavailableView {
                        Label("No flagged groups", symbol: .done)
                    } description: {
                        Text("Groups that members report will show up here.")
                    }
                } else {
                    ForEach(store.flaggedGroups) { group in
                        HarakaCard {
                            ActionRequiredRow(
                                symbol: .community,
                                tint: .coralStrong,
                                background: .coralTint,
                                title: Text(verbatim: group.name),
                                subtitle: Text("\(group.reason) · \(group.memberCount) members")
                            ) {
                                EmptyView()
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Text("Group moderation is part of the Community update. Until then, flagged groups are listed here for the admin team.")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                        .padding(.horizontal, Spacing.xSmall)
                }
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .contentMargins(.bottom, tabBarHeight, for: .scrollContent)
        .background(.appBackground)
        .navigationTitle("Flagged groups")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview("Flagged groups") {
    NavigationStack {
        FlaggedGroupsView()
    }
    .environment(AdminStore())
}
