import SwiftUI

/// Member › Community tab root. Holds the Feed / Challenges / Groups control that every
/// Community screen shares. Owner: Khalid.
/// Feed is Screen 11.1 and Groups lead to Screen 11.2 (Feature F11), Challenges is Screen 10.1 (Feature F10).
/// The tab view wraps it in its own NavigationStack, so this tab's routes are declared here.
struct CommunityRootView: View {
    @State private var section: CommunitySection = .feed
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
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: CommunityRoute.messages) {
                    Label("Messages", symbol: .messages)
                }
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
    .environment(ChallengeStore())
    .environment(CommunityStore())
    .environment(ChatStore())
    .environment(WorkoutStore())
}
