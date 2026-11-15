import SwiftUI

enum MemberTab: Hashable {
    case home
    case train
    case nutrition
    case community
    case profile
}

/// Member tab bar: Home · Train · Nutrition · Community · Profile.
/// Each tab owns its own NavigationStack, so its back stack survives tab switches.
struct MemberTabView: View {
    @State private var selection: MemberTab = .home

    var body: some View {
        TabView(selection: $selection) {
            Tab("Home", systemImage: "house", value: MemberTab.home) {
                NavigationStack { HomeRootView() }
            }
            .accessibilityIdentifier("tab.member.home")

            Tab("Train", systemImage: "dumbbell", value: MemberTab.train) {
                NavigationStack { TrainRootView() }
            }
            .accessibilityIdentifier("tab.member.train")

            Tab("Nutrition", systemImage: "fork.knife", value: MemberTab.nutrition) {
                NavigationStack { NutritionRootView() }
            }
            .accessibilityIdentifier("tab.member.nutrition")

            Tab("Community", systemImage: "person.2", value: MemberTab.community) {
                NavigationStack { CommunityRootView() }
            }
            .accessibilityIdentifier("tab.member.community")

            Tab("Profile", systemImage: "person", value: MemberTab.profile) {
                NavigationStack { ProfileRootView() }
            }
            .accessibilityIdentifier("tab.member.profile")
        }
        .tint(.primaryAction)
    }
}

#Preview {
    MemberTabView()
        .environment(AppState())
}
