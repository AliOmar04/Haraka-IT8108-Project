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

    var symbol: AppSymbol {
        switch self {
        case .home: .home
        case .train: .train
        case .nutrition: .food
        case .community: .community
        case .profile: .profile
        }
    }

    var accessibilityIdentifier: String { "tab.member.\(self)" }
}

/// Member tab bar: Home · Train · Nutrition · Community · Profile, plus the separate orange
/// `+` (Quick Log) button on Home's main screen. Each tab owns its own NavigationStack, so its back stack survives
/// tab switches. Quick Log opens as a sheet over whichever tab is showing.
struct MemberTabView: View {
    /// The selected tab and the Quick Log sheet. Shared with the screens through the
    /// environment, so a screen can send the member to another tab (see `MemberTabRouter`).
    @State private var router = MemberTabRouter()

    var body: some View {
        @Bindable var router = router

        HarakaTabScaffold(selection: $router.selection) { tab in
            root(for: tab)
        } trailing: {
            QuickLogButton {
                router.isQuickLogPresented = true
            }
        }
        .sheet(isPresented: $router.isQuickLogPresented) {
            QuickLogSheet()
        }
        .tracksProgress()
        .environment(router)
    }

    @ViewBuilder
    private func root(for tab: MemberTab) -> some View {
        switch tab {
        // Quick Log records Home's wellness data, so the `+` shows on Home's main screen only.
        case .home: HomeRootView().showsFloatingAction()
        case .train: TrainRootView()
        case .nutrition: NutritionRootView()
        case .community: CommunityRootView()
        case .profile: ProfileRootView()
        }
    }
}

/// The Member tab bar's state: the selected tab and whether Quick Log is open. `MemberTabView`
/// owns it and injects it with `.environment(_:)`, so a screen can send the member to another
/// tab, e.g. Wellness Score's Eat row opens Nutrition. Screens read it as an optional
/// (`@Environment(MemberTabRouter.self) private var router: MemberTabRouter?`), so in a screen's
/// own preview, where it isn't injected, the link simply does nothing.
@Observable
final class MemberTabRouter {
    var selection: MemberTab = .home
    var isQuickLogPresented = false

    /// Switches to `tab`, closing Quick Log if it is open.
    func open(_ tab: MemberTab) {
        isQuickLogPresented = false
        selection = tab
    }
}

/// Orange Liquid Glass circle with a white `+`, floating above the tab bar (Member only).
/// `HarakaTabScaffold` floats it above the trailing end of the system tab bar.
private struct QuickLogButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            label
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Quick Log")
        .accessibilityIdentifier("quickLog.button")
        .accessibilityShowsLargeContentViewer()
    }

    private var label: some View {
        Image(symbol: .add)
            .font(.title2.weight(.semibold))
            .foregroundStyle(.textOnAction)
            .frame(width: Size.quickLogButton, height: Size.quickLogButton)
            // Glass tinted with the primary action colour: still the one orange action, but it
            // catches light like the tab bar beside it. `.interactive()` reacts to touches.
            .glassEffect(.regular.tint(.primaryAction).interactive(), in: .circle)
            .contentShape(.circle)
    }
}

#Preview {
    MemberTabView()
        .environment(AppState())
        .environment(WorkoutStore())
        .environment(GroupActivityStore())
        .environment(FriendStore())
        .environment(ChallengeStore())
        .environment(WellnessStore())
        .environment(HarakaAIStore())
        .environment(CommunityStore())
        .environment(ChatStore())
        .environment(HabitStore())
        .environment(AchievementStore())
        .environment(ExpertStore())
        .environment(NutritionStore())
        .environment(MemberAdvisorStore())
}

#Preview("Member — RTL") {
    MemberTabView()
        .environment(AppState())
        .environment(WorkoutStore())
        .environment(GroupActivityStore())
        .environment(FriendStore())
        .environment(ChallengeStore())
        .environment(WellnessStore())
        .environment(HarakaAIStore())
        .environment(CommunityStore())
        .environment(ChatStore())
        .environment(HabitStore())
        .environment(AchievementStore())
        .environment(ExpertStore())
        .environment(NutritionStore())
        .environment(MemberAdvisorStore())
        .environment(\.layoutDirection, .rightToLeft)
}
