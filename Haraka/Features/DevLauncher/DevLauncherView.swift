#if DEBUG
import SwiftUI

// DEBUG-only role picker shown instead of Sign In (Feature 1) while the foundation is built.
// Developer tooling, not app UI: its copy uses `Text(verbatim:)` so it stays out of the
// String Catalog and never reaches translators.

struct DevLauncherView: View {
    @Environment(AppState.self) private var appState
    @State private var firebase: FirebaseStatus = .checking

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.cardGap) {
                header

                ForEach(UserRole.allCases) { role in
                    roleRow(role)
                }

                Text(verbatim: "Debug builds only. Replaced by Sign In (Screen 1.1 · Feature 1).")
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, Spacing.small)

                Text(verbatim: firebase.message)
                    .font(.haraka.caption)
                    .foregroundStyle(firebase.isFailure ? Color.alert : Color.textSecondary)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("devLauncher.firebase")
            }
            .padding(.horizontal, Spacing.screenMargin)
            .padding(.bottom, Spacing.cardGap)
        }
        .background(.appBackground)
        .task {
            // UI tests (`-sampleData`) must not touch the real database.
            if FirebaseSetup.usesSampleData {
                firebase = .sampleData
                return
            }
            // Shows whether the app can reach the team's Firebase project.
            switch await FirebaseSetup.checkConnection() {
            case .connected: firebase = .connected
            case .failed(let reason): firebase = .failed(reason)
            }
        }
    }

    /// Whether the app can reach Firebase, shown at the bottom of the launcher.
    private enum FirebaseStatus {
        case checking
        case sampleData
        case connected
        case failed(String)

        var message: String {
            switch self {
            case .checking: "Firebase: checking…"
            case .sampleData: "Firebase: off (sample data)"
            case .connected: "Firebase: connected ✓"
            case .failed(let reason): "Firebase: not connected — \(reason)"
            }
        }

        var isFailure: Bool {
            if case .failed = self { true } else { false }
        }
    }

    private var header: some View {
        VStack(spacing: Spacing.small) {
            Image(.harakaLogo)
                .resizable()
                .scaledToFit()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text(verbatim: "Haraka")
                .font(.haraka.largeTitle)
                .foregroundStyle(.textPrimary)
            Text(verbatim: "Developer launcher · choose a role")
                .font(.haraka.body)
                .foregroundStyle(.textSecondary)
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, Spacing.cardGap * 2)
    }

    private func roleRow(_ role: UserRole) -> some View {
        Button {
            Task {
                // The mock session never fails; real sign-in errors are Feature 1's concern.
                try? await appState.signIn(as: role)
            }
        } label: {
            HarakaCard {
                HStack(spacing: Spacing.cardGap) {
                    Image(symbol: icon(for: role))
                        .font(.haraka.headline)
                        .foregroundStyle(.indigoStrong)
                        .frame(width: Size.iconCircle, height: Size.iconCircle)
                        .background(.indigoTint, in: .circle)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(verbatim: continueTitle(for: role))
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        Text(verbatim: tabSummary(for: role))
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Image(symbol: .disclosure)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("devLauncher.\(role.rawValue)")
    }

    private func continueTitle(for role: UserRole) -> String {
        switch role {
        case .member: "Continue as Member"
        case .coach: "Continue as Coach"
        case .advisor: "Continue as Advisor"
        case .admin: "Continue as Admin"
        }
    }

    private func tabSummary(for role: UserRole) -> String {
        switch role {
        case .member: "Home · Train · Nutrition · Community · Profile"
        case .coach: "Clients · Programs · Messages · Schedule · Profile"
        case .advisor: "Clients · Meal Plans · Messages · Schedule · Profile"
        case .admin: "Overview · Reports · Verify · Users · Settings"
        }
    }

    private func icon(for role: UserRole) -> AppSymbol {
        switch role {
        case .member: .profile
        case .coach: .train
        case .advisor: .food
        case .admin: .verify
        }
    }
}

/// Signs out and goes back to the sign-in screen. On every role's Profile.
/// (Kept the old accessibility identifier so the UI tests that switch role still work.)
struct SwitchRoleButton: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        SecondaryButton("Sign out", symbol: .signOut) {
            Task {
                try? await appState.signOut()
            }
        }
        .frame(maxWidth: Size.controlMaxWidth)
        .accessibilityIdentifier("devLauncher.switchRole")
    }
}

#Preview("DevLauncher") {
    DevLauncherView()
        .environment(AppState())
}

#Preview("DevLauncher — RTL") {
    DevLauncherView()
        .environment(AppState())
        .environment(\.layoutDirection, .rightToLeft)
}
#endif
