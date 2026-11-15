import SwiftUI

enum AdminTab: Hashable {
    case overview
    case reports
    case verify
    case users
    case settings
}

/// Admin tab bar: Overview · Reports · Verify · Users · Settings.
/// Each tab owns its own NavigationStack, so its back stack survives tab switches.
struct AdminTabView: View {
    @State private var selection: AdminTab = .overview

    var body: some View {
        TabView(selection: $selection) {
            Tab("Overview", systemImage: "chart.bar", value: AdminTab.overview) {
                NavigationStack { AdminOverviewRootView() }
            }
            .accessibilityIdentifier("tab.admin.overview")

            Tab("Reports", systemImage: "flag", value: AdminTab.reports) {
                NavigationStack { ReportsRootView() }
            }
            .accessibilityIdentifier("tab.admin.reports")

            Tab("Verify", systemImage: "checkmark.shield", value: AdminTab.verify) {
                NavigationStack { VerifyRootView() }
            }
            .accessibilityIdentifier("tab.admin.verify")

            Tab("Users", systemImage: "person.3", value: AdminTab.users) {
                // Not specified in the Design Document.
                NavigationStack { PlaceholderScreen(title: "Users") }
            }
            .accessibilityIdentifier("tab.admin.users")

            Tab("Settings", systemImage: "gearshape", value: AdminTab.settings) {
                // Not specified in the Design Document.
                NavigationStack { PlaceholderScreen(title: "Settings", showsSwitchRole: true) }
            }
            .accessibilityIdentifier("tab.admin.settings")
        }
        .tint(.primaryAction)
    }
}

#Preview {
    AdminTabView()
        .environment(AppState())
}
