import SwiftUI

/// Top-level router. Shows the sign-in flow (Feature 1) when signed out, otherwise the signed-in
/// role's tab bar. While the app checks whether someone is still signed in, it shows the logo.
///
/// UI tests start with `-sampleData` and get the Debug developer role picker instead of Sign In,
/// so their sign-in step stays one tap. Adding `-signInFlow` shows the real Sign In with the
/// in-memory accounts (sample account: naser@example.com / Haraka123).
struct RootView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        Group {
            switch appState.phase {
            case .signedOut:
                if appState.isRestoringSession {
                    LaunchView()
                } else if showsDeveloperLauncher {
                    #if DEBUG
                    DevLauncherView()
                    #endif
                } else {
                    OnboardingFlow()
                }
            case .signedIn(.member):
                MemberTabView()
            case .signedIn(.coach):
                CoachTabView()
            case .signedIn(.advisor):
                AdvisorTabView()
            case .signedIn(.admin):
                AdminTabView()
            }
        }
        .task {
            await appState.restoreSession()
        }
    }

    private var showsDeveloperLauncher: Bool {
        #if DEBUG
        return FirebaseSetup.usesSampleData && !CommandLine.arguments.contains("-signInFlow")
        #else
        return false
        #endif
    }
}

// Same stores as `HarakaApp`, so every role's screens work after picking a role in the preview.
#Preview("Signed out") {
    RootView()
        .environment(AppState())
        .environment(WorkoutStore())
        .environment(GroupActivityStore())
        .environment(FriendStore())
        .environment(ChallengeStore())
        .environment(CommunityStore())
        .environment(ChatStore())
        .environment(CoachStore())
        .environment(ExpertStore())
        .environment(AdminStore())
        .environment(WellnessStore())
        .environment(HarakaAIStore())
        .environment(HabitStore())
        .environment(AchievementStore())
        .environment(NutritionStore())
        .environment(MemberAdvisorStore())
        .environment(AdvisorHubStore())
}
