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
/// `+` (Quick Log) button. Each tab owns its own NavigationStack, so its back stack survives
/// tab switches. Quick Log opens as a sheet over whichever tab is showing.
struct MemberTabView: View {
    @Environment(WorkoutStore.self) private var workouts
    @State private var selection: MemberTab = .home
    @State private var isQuickLogPresented = false
    @State private var nutrition: NutritionStore
    @State private var achievements: AchievementStore
    @State private var unlockedBadge: AchievementBadge?
    let memberID: String

    init(memberID: String = "preview") {
        self.memberID = memberID
        let defaults: UserDefaults? = FirebaseSetup.usesSampleData || memberID == "preview" ? nil : .standard
        _nutrition = State(initialValue: NutritionStore(memberID: memberID, defaults: defaults))
        _achievements = State(initialValue: AchievementStore(memberID: memberID, defaults: defaults))
    }

    var body: some View {
        HarakaTabScaffold(selection: $selection) { tab in
            root(for: tab)
        } trailing: {
            QuickLogButton {
                isQuickLogPresented = true
            }
        }
        .sheet(isPresented: $isQuickLogPresented) {
            QuickLogSheet()
        }
        .sheet(item: $unlockedBadge, onDismiss: showNextBadge) { badge in
            BadgeUnlockedView(badge: badge) { unlockedBadge = nil }
                .interactiveDismissDisabled()
        }
        .onChange(of: selection) {
            if selection == .profile { updateAchievements() }
        }
    }

    private func updateAchievements() {
        achievements.record(nutritionDays: nutrition.loggedDays, workout: workouts.lastSavedWorkout)
        showNextBadge()
    }

    private func showNextBadge() {
        guard unlockedBadge == nil, !isQuickLogPresented, let badge = achievements.pending.first else { return }
        achievements.acknowledge(badge)
        unlockedBadge = badge
    }

    @ViewBuilder
    private func root(for tab: MemberTab) -> some View {
        switch tab {
        case .home: HomeRootView()
        case .train: TrainRootView(onWorkoutDismissed: updateAchievements)
        case .nutrition: NutritionRootView(store: nutrition, memberID: memberID, onLoggingDismissed: updateAchievements)
        case .community: CommunityRootView()
        case .profile: ProfileRootView(achievements: achievements, nutrition: nutrition, workouts: workouts)
        }
    }
}

/// Orange Liquid Glass circle with a white `+`, beside the tab bar (Member only).
/// It sits in the same `GlassEffectContainer` as the tab bar (see `HarakaBottomBar`).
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
        .environment(ChallengeStore())
}

#Preview("Member — RTL") {
    MemberTabView()
        .environment(AppState())
        .environment(WorkoutStore())
        .environment(GroupActivityStore())
        .environment(ChallengeStore())
        .environment(\.layoutDirection, .rightToLeft)
}
