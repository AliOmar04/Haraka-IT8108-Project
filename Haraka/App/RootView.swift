import SwiftUI

/// Top-level router. Shows the sign-in flow when signed out, otherwise the signed-in
/// role's home. In DEBUG builds the sign-in flow is the developer role picker.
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
        case .signedIn(let role):
            // TODO(Step G): Replace with the role's tab view.
            SignedInPlaceholderView(role: role, userName: appState.currentUser?.name ?? "")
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

/// Temporary signed-in screen until the role tab bars are added in Step G.
private struct SignedInPlaceholderView: View {
    let role: UserRole
    let userName: String

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.cardGap) {
            Text(role.title)
                .font(.haraka.largeTitle)
                .foregroundStyle(.textPrimary)
            Text(verbatim: userName)
                .font(.haraka.body)
                .foregroundStyle(.textSecondary)
            Text(verbatim: "Tab bar placeholder — added in foundation Step G.")
                .font(.haraka.subheadline)
                .foregroundStyle(.textSecondary)
            #if DEBUG
            SwitchRoleButton()
            #endif
        }
        .padding(Spacing.screenMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.appBackground)
        // Keep children as separate elements so the identifier applies to the container only.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("root.signedIn.\(role.rawValue)")
    }
}

#Preview("Signed out") {
    RootView()
        .environment(AppState())
}
