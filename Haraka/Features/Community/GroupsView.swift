import SwiftUI

/// The Groups section of the Community tab: the member's groups and groups to discover.
/// Each row opens Screen 11.2 Group Page · Feature F11 · Owner: Khalid.
struct GroupsView: View {
    @Environment(CommunityStore.self) private var store

    @State private var isCreating = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.cardGap) {
            if !store.hasLoaded {
                SkeletonCards()
            } else if store.didFailToLoad {
                ContentUnavailableView {
                    Label("Couldn't load your groups", symbol: .community)
                } actions: {
                    Button("Try Again") {
                        Task { await store.load() }
                    }
                }
            } else {
                content
            }
        }
        .task {
            if !store.hasLoaded { await store.load() }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isCreating = true
                } label: {
                    Label("New group", symbol: .add)
                }
                .accessibilityIdentifier("groups.create")
            }
        }
        .sheet(isPresented: $isCreating) {
            CreateGroupView()
        }
    }

    @ViewBuilder
    private var content: some View {
        let joined = store.joinedGroups
        let others = store.suggestedGroups

        if joined.isEmpty && others.isEmpty {
            ContentUnavailableView {
                Label("No groups yet", symbol: .community)
            } description: {
                Text("Groups near you appear here.")
            }
        }
        if !joined.isEmpty {
            Text("Your groups")
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)
                .accessibilityAddTraits(.isHeader)
            CardGrid {
                ForEach(joined) { row($0) }
            }
        }
        if !others.isEmpty {
            Text("Discover")
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Spacing.small)
            CardGrid {
                ForEach(others) { row($0) }
            }
        }
    }

    private func row(_ group: CommunityGroup) -> some View {
        NavigationLink(value: CommunityRoute.group(group.id)) {
            HarakaCard {
                HStack(spacing: Spacing.cardGap) {
                    GroupAvatar(isPublic: group.isPublic)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: group.name)
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        Text(verbatim: CommunityFormat.groupInfo(group))
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(symbol: .disclosure)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("group.row.\(group.id)")
    }
}

/// A round group icon: people for a public group, a lock for a private one.
struct GroupAvatar: View {
    let isPublic: Bool

    var body: some View {
        Image(symbol: isPublic ? .community : .privateGroup)
            .font(.haraka.subheadline)
            .foregroundStyle(.textLink)
            .frame(width: Size.iconCircle, height: Size.iconCircle)
            .background(.igniteTint, in: .circle)
            .accessibilityHidden(true)
    }
}
