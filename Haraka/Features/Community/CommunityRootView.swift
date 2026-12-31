import SwiftUI

/// Member › Community tab root. Holds the Feed / Challenges / Groups control that every
/// Community screen shares. Owner: Khalid.
/// Feed is Screen 11.1 and Groups lead to Screen 11.2 (Feature F11), Challenges is Screen 10.1 (Feature F10).
/// The tab view wraps it in its own NavigationStack, so this tab's routes are declared here.
struct CommunityRootView: View {
    @Environment(FriendStore.self) private var friendStore
    @Environment(CommunityStore.self) private var communityStore
    @Environment(ChallengeStore.self) private var challengeStore
    @Environment(WorkoutStore.self) private var workoutStore
    @Environment(ChatStore.self) private var chatStore
    @State private var section: CommunitySection = .feed
    /// The friends the feed was last loaded for.
    @State private var knownFriendIDs: Set<String>?
    /// How far the floating tab bar reaches up the screen, so the last card can scroll clear of it.
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                Picker("Section", selection: $section) {
                    ForEach(CommunitySection.allCases) { section in
                        Text(section.title).tag(section)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: Size.controlMaxWidth)
                .accessibilityIdentifier("community.segment")

                switch section {
                case .feed:
                    FeedView { section = .groups }
                case .challenges:
                    ChallengesView()
                case .groups:
                    GroupsView()
                }
            }
            .screenMargins()
            .padding(.bottom, Spacing.cardGap)
        }
        .contentMargins(.bottom, tabBarHeight, for: .scrollContent)
        .background(.appBackground)
        .navigationTitle("Community")
        .navigationBarTitleDisplayMode(.large)
        .refreshable {
            // Together, so a slow feed doesn't hold up the challenges.
            async let feed: Void = communityStore.load()
            async let challenges: Void = challengeStore.load()
            _ = await (feed, challenges)
            // A shared workout that couldn't be posted earlier is tried again.
            await communityStore.publishSharedWorkouts(workoutStore.history)
        }
        // Friend requests arrive while this tab is open.
        .task { await friendStore.watch() }
        // Keeps the unread badge on Messages up to date.
        .task { await chatStore.watchInbox() }
        // A new friend's "Friends" posts appear, and a removed friend's go.
        .task(id: friendStore.friendIDs) {
            guard let friendIDs = friendStore.friendIDs else { return }
            let isChange = knownFriendIDs != nil && knownFriendIDs != friendIDs
            knownFriendIDs = friendIDs
            if isChange { await communityStore.load() }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: CommunityRoute.friends) {
                    Label("Friends", symbol: .addUser)
                }
                .badge(friendStore.requests.count)
                .accessibilityIdentifier("community.friends")
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: CommunityRoute.messages) {
                    Label("Messages", symbol: .messages)
                }
                .badge(chatStore.unreadTotal)
                .accessibilityIdentifier("community.messages")
            }
        }
        .navigationDestination(for: ChallengeRoute.self) { route in
            route.screen
        }
        .navigationDestination(for: CommunityRoute.self) { route in
            route.screen
        }
    }
}

/// The Feed / Challenges / Groups control.
enum CommunitySection: String, CaseIterable, Identifiable {
    case feed
    case challenges
    case groups

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .feed: "Feed"
        case .challenges: "Challenges"
        case .groups: "Groups"
        }
    }
}

#Preview("Community") {
    NavigationStack {
        CommunityRootView()
    }
    .environment(FriendStore())
    .environment(ChallengeStore())
    .environment(CommunityStore())
    .environment(ChatStore())
    .environment(WorkoutStore())
}
