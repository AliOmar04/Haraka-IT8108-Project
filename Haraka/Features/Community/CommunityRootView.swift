import SwiftUI

/// Member › Community tab root. Holds the Feed / Challenges / Groups control that every
/// Community screen shares. Owner: Khalid.
/// Feed is Screen 11.1 (Feature F11), Challenges is Screen 10.1 (Feature F10).
/// The tab view wraps it in its own NavigationStack, so this tab's routes are declared here.
struct CommunityRootView: View {
    @State private var section: CommunitySection = .feed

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
                    comingSoon("11.1 Community Feed")
                case .challenges:
                    ChallengesView()
                case .groups:
                    comingSoon("11.2 Group Page")
                }
            }
            .screenMargins()
            .padding(.bottom, Spacing.cardGap)
        }
        .background(.appBackground)
        .navigationTitle("Community")
        .navigationBarTitleDisplayMode(.large)
        .navigationDestination(for: ChallengeRoute.self) { route in
            route.screen
        }
    }

    /// Stand-in for the Feature 11 screens until they are built.
    private func comingSoon(_ screen: String) -> some View {
        HarakaCard {
            Text(verbatim: "\(screen) — Feature F11 · Owner: Khalid")
                .font(.haraka.subheadline)
                .foregroundStyle(.textSecondary)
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
    .environment(WorkoutStore())
}
