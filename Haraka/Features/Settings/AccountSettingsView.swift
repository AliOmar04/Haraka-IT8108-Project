import SwiftUI

/// Account Settings · Owner: Tariq. The menu of everything a member can change about their
/// account: profile and health profile, privacy, password, notifications and deleting the account.
struct AccountSettingsView: View {
    @Environment(AccountSettingsStore.self) private var store
    @Environment(AppState.self) private var appState

    /// Staff (coach, advisor, admin) have no health profile or member privacy to manage.
    private var isMember: Bool { appState.currentRole == .member }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                HarakaCard {
                    HStack(spacing: Spacing.cardGap) {
                        Text(verbatim: String(store.profile.name.prefix(1)).uppercased())
                            .font(.haraka.title)
                            .foregroundStyle(.textPrimary)
                            .frame(width: Size.iconCircle, height: Size.iconCircle)
                            .background(.border, in: .circle)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: store.profile.name)
                                .font(.haraka.headline)
                                .foregroundStyle(.textPrimary)
                            Text(store.privacy.visibility.title)
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("settings.header")

                SettingsLinkRow(route: .editProfile, symbol: .profile, title: "Edit profile", subtitle: isMember ? "Name, gender, goals, age, height and weight" : "Your name and gender", identifier: "settings.editProfile")
                if isMember {
                    SettingsLinkRow(route: .privacy, symbol: .privateGroup, title: "Privacy", subtitle: "Who sees your profile and progress", identifier: "settings.privacy")
                }
                SettingsLinkRow(route: .password, symbol: .verify, title: "Change password", subtitle: "Use a new password to sign in", identifier: "settings.password")
                SettingsLinkRow(route: .notifications, symbol: .notifications, title: "Notifications", subtitle: "Bookings, feedback and updates", identifier: "settings.notifications")
                // An Admin account is run by the team, so it can't be deleted from the app.
                if appState.currentRole != .admin {
                    SettingsLinkRow(route: .deleteAccount, symbol: .delete, title: "Delete account", subtitle: "Remove your account and data for good", tint: .alert, identifier: "settings.deleteAccount")
                }
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .clearsFloatingTabBar()
        .background(.appBackground)
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.large)
        .task {
            if !store.hasLoaded { await store.load() }
        }
    }
}

#Preview("Account Settings") {
    NavigationStack {
        AccountSettingsView()
            .settingsDestinations()
    }
    .environment(AppState())
    .environment(AccountSettingsStore())
    .environment(NotificationStore())
}
