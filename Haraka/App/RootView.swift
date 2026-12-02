import SwiftUI

/// Top-level router. Shows the sign-in flow when signed out, otherwise the signed-in
/// role's tab bar. In DEBUG builds the sign-in flow is the developer role picker.
struct RootView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        switch appState.phase {
        case .signedOut:
            #if DEBUG
            DevLauncherView()
            #else
            SignInPlaceholderView()
            #endif
        case .signedIn(.member):
            MemberTabView(memberID: appState.currentUser?.id ?? "preview")
        case .signedIn(.coach):
            CoachTabView()
        case .signedIn(.advisor):
            AdvisorTabView()
        case .signedIn(.admin):
            AdminTabView()
        }
    }
}

/// Release-build stand-in for Sign In until Feature 1 is built.
private struct SignInPlaceholderView: View {
    var body: some View {
        VStack(spacing: Spacing.small) {
            Image(.harakaLogo)
                .resizable()
                .scaledToFit()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text(verbatim: "Sign In — Feature 1")
                .font(.haraka.title)
                .foregroundStyle(.textPrimary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.appBackground)
    }
}

// Same stores as `HarakaApp`, so every role's screens work after picking a role in the preview.
#Preview("Signed out") {
    RootView()
        .environment(AppState())
        .environment(WorkoutStore())
        .environment(GroupActivityStore())
        .environment(ChallengeStore())
        .environment(CoachStore())
}
