import SwiftUI

enum MemberTab: HarakaTab {
    case home
    case train
    case nutrition
    case community
    case profile

    var title: LocalizedStringResource {
        switch self {
        case .home: "Home"
        case .train: "Train"
        case .nutrition: "Nutrition"
        case .community: "Community"
        case .profile: "Profile"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .train: "dumbbell"
        case .nutrition: "fork.knife"
        case .community: "person.2"
        case .profile: "person"
        }
    }

    var accessibilityIdentifier: String { "tab.member.\(self)" }
}

/// Member tab bar: Home · Train · Nutrition · Community · Profile.
/// Each tab owns its own NavigationStack, so its back stack survives tab switches.
struct MemberTabView: View {
    @State private var selection: MemberTab = .home

    var body: some View {
        HarakaTabScaffold(selection: $selection) { tab in
            root(for: tab)
        }
    }

    @ViewBuilder
    private func root(for tab: MemberTab) -> some View {
        switch tab {
        case .home: HomeRootView()
        case .train: TrainRootView()
        case .nutrition: NutritionRootView()
        case .community: CommunityRootView()
        case .profile: ProfileRootView()
        }
    }
}

#Preview {
    MemberTabView()
        .environment(AppState())
}
