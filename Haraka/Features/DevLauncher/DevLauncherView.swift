#if DEBUG
import SwiftUI

// DEBUG-only role picker shown instead of Sign In (Feature 1) while the foundation is built.
// Developer tooling, not app UI: its copy uses `Text(verbatim:)` so it stays out of the
// String Catalog and never reaches translators.

struct DevLauncherView: View {
    @Environment(AppState.self) private var appState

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
            }
            .padding(.horizontal, Spacing.screenMargin)
            .padding(.bottom, Spacing.cardGap)
        }
        .background(.appBackground)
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
                    Image(systemName: icon(for: role))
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

                    Image(systemName: "chevron.forward")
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

    private func icon(for role: UserRole) -> String {
        switch role {
        case .member: "person"
        case .coach: "dumbbell"
        case .advisor: "fork.knife"
        case .admin: "checkmark.shield"
        }
    }
}

/// DEBUG-only button that signs out and returns to the role picker.
/// Place it on each role's Profile / Settings placeholder.
struct SwitchRoleButton: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        PillButton("Switch role") {
            Task {
                try? await appState.signOut()
            }
        }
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
