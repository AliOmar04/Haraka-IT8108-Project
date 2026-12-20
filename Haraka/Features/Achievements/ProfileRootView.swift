import SwiftUI

/// Member › Profile tab root — Screen 9.0 Profile · Feature F9 · Owner: Ali.
/// Foundation placeholder: the feature owner replaces this view's body with the real screen.
/// The tab view wraps it in its own NavigationStack, so declare this feature's routes here.
struct ProfileRootView: View {
    var body: some View {
        PlaceholderScreen(title: "Profile", screen: "9.0 Profile", feature: "F9", owner: "Ali", showsSwitchRole: true)
            // Account Settings and the notification bell (Tariq). Ali's Profile screen can keep
            // these two modifiers when it replaces the placeholder above.
            .safeAreaInset(edge: .top) {
                SettingsLinkRow(route: .account, symbol: .settings, title: "Account settings", subtitle: "Profile, privacy, password and notifications", identifier: "profile.accountSettings")
                    .screenMargins()
                    .padding(.top, Spacing.small)
            }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { NotificationBellButton() } }
            .settingsDestinations()
    }
}

#Preview {
    NavigationStack {
        ProfileRootView()
    }
    .environment(AppState())
    .environment(AccountSettingsStore())
    .environment(NotificationStore())
}
