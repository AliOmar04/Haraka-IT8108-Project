import SwiftUI

/// Groups flagged for review, opened from "Action required" on the Admin Overview · Feature F15.
/// For each group the admin can warn its owner, remove the group (after a confirmation) or dismiss
/// the flag. The chosen pill turns green for a moment, then the group leaves the list.
struct FlaggedGroupsView: View {
    @Environment(AdminStore.self) private var store
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    /// Groups decided a moment ago, with the decision. They stay for a moment, then fold away.
    @State private var decided: [FlaggedGroup.ID: GroupModerationAction] = [:]
    @State private var decidedGroups: [FlaggedGroup] = []
    @State private var groupToRemove: FlaggedGroup?
    @State private var isSaving = false
    @State private var didFail = false

    private var rows: [FlaggedGroup] {
        let live = store.openFlaggedGroups
        let leaving = decidedGroups.filter { gone in !live.contains { $0.id == gone.id } }
        return live + leaving
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                if rows.isEmpty {
                    ContentUnavailableView {
                        Label("No flagged groups", symbol: .done)
                    } description: {
                        Text("Groups that members report will show up here.")
                    }
                    .accessibilityIdentifier("groups.empty")
                } else {
                    ForEach(rows) { group in
                        card(for: group)
                            .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .top)))
                    }
                    Text("Warning tells the group's owner to fix the problem. Removing closes the group for everyone.")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                        .padding(.horizontal, Spacing.xSmall)
                }
            }
            .harakaAnimation(Motion.standard, value: rows.map(\.id))
            .readableColumn()
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .contentMargins(.bottom, tabBarHeight, for: .scrollContent)
        .background(.appBackground)
        .navigationTitle("Flagged groups")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "Remove this group?",
            isPresented: Binding(get: { groupToRemove != nil }, set: { if !$0 { groupToRemove = nil } }),
            titleVisibility: .visible,
            presenting: groupToRemove
        ) { group in
            Button("Remove \(group.name)", role: .destructive) { perform(.removeGroup, on: group) }
                .accessibilityIdentifier("groups.confirmRemove")
            Button("Cancel", role: .cancel) {}
        } message: { group in
            Text("\(group.memberCount) members will lose access to the group.")
        }
        .alert("Couldn't save your decision", isPresented: $didFail) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    private func card(for group: FlaggedGroup) -> some View {
        let answer = decided[group.id]
        return HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                ActionRequiredRow(
                    symbol: .community,
                    tint: .coralStrong,
                    background: .coralTint,
                    title: Text(verbatim: group.name),
                    subtitle: Text("\(group.reason) · \(group.memberCount) members")
                ) {
                    EmptyView()
                }
                .accessibilityElement(children: .combine)

                // The same gap as the report actions, so the three are easy to tell apart and tap.
                HStack(spacing: Spacing.cardGap) {
                    ConfirmPillButton("Warn Owner", confirmedTitle: "Warned", style: .emphasized, isConfirmed: .constant(answer == .warnOwner)) {
                        perform(.warnOwner, on: group)
                    }
                    .accessibilityIdentifier("groups.warn.\(group.id)")

                    ConfirmPillButton("Remove", confirmedTitle: "Removed", style: .neutral, isConfirmed: .constant(answer == .removeGroup)) {
                        groupToRemove = group
                    }
                    .accessibilityIdentifier("groups.remove.\(group.id)")

                    ConfirmPillButton("Dismiss", confirmedTitle: "Dismissed", style: .neutral, isConfirmed: .constant(answer == .dismiss)) {
                        perform(.dismiss, on: group)
                    }
                    .accessibilityIdentifier("groups.dismiss.\(group.id)")
                }
                .allowsHitTesting(answer == nil && !isSaving)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("groups.row.\(group.id)")
    }

    private func perform(_ action: GroupModerationAction, on group: FlaggedGroup) {
        guard !isSaving else { return }
        isSaving = true
        Task {
            do {
                try await store.resolveGroup(group.id, with: action)
                decided[group.id] = action
                decidedGroups.append(group)
                isSaving = false
                // Let the pill show its green state for a moment, then the group folds away.
                try? await Task.sleep(for: .seconds(1.2))
                decided[group.id] = nil
                decidedGroups.removeAll { $0.id == group.id }
            } catch {
                isSaving = false
                didFail = true
            }
        }
    }
}

#Preview("Flagged groups") {
    NavigationStack {
        FlaggedGroupsView()
    }
    .environment(AdminStore())
}
