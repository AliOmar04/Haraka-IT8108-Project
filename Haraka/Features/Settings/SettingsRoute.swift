import SwiftUI

/// Screens pushed from Account Settings and the notification bell. The tab root that shows the
/// links registers them once with `settingsDestinations()`.
enum SettingsRoute: Hashable {
    case account
    case editProfile
    case privacy
    case password
    case deleteAccount
    case notifications

    @ViewBuilder
    var screen: some View {
        switch self {
        case .account: AccountSettingsView()
        case .editProfile: EditProfileView()
        case .privacy: PrivacySettingsView()
        case .password: ChangePasswordView()
        case .deleteAccount: DeleteAccountView()
        case .notifications: NotificationsView()
        }
    }
}

extension View {
    /// Registers the settings screens. Apply once, on the root of the tab that links to them.
    func settingsDestinations() -> some View {
        navigationDestination(for: SettingsRoute.self) { route in
            route.screen
        }
    }
}

/// A row that opens a settings screen: icon, title, short description and a disclosure arrow.
struct SettingsLinkRow: View {
    let route: SettingsRoute
    let symbol: AppSymbol
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    var tint: Color = .igniteStrong
    let identifier: String

    var body: some View {
        NavigationLink(value: route) {
            HarakaCard {
                HStack(spacing: Spacing.cardGap) {
                    Image(symbol: symbol)
                        .font(.title3)
                        .foregroundStyle(tint)
                        .frame(minWidth: 32)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                        Text(subtitle)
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
        .accessibilityIdentifier(identifier)
    }
}
