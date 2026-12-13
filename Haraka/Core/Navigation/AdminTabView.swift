import SwiftUI

enum AdminTab: HarakaTab {
    case overview
    case reports
    case verify
    case users
    case settings

    var title: LocalizedStringResource {
        switch self {
        case .overview: "Overview"
        case .reports: "Reports"
        case .verify: "Verify"
        case .users: "Users"
        case .settings: "Settings"
        }
    }

    var symbol: AppSymbol {
        switch self {
        case .overview: .overview
        case .reports: .reports
        case .verify: .verify
        case .users: .people
        case .settings: .settings
        }
    }

    var accessibilityIdentifier: String { "tab.admin.\(self)" }
}

/// Admin tab bar: Overview · Reports · Verify · Users · Settings.
/// Each tab owns its own NavigationStack, so its back stack survives tab switches.
struct AdminTabView: View {
    @State private var selection: AdminTab = .overview

    var body: some View {
        HarakaTabScaffold(selection: $selection) { tab in
            root(for: tab)
        }
    }

    @ViewBuilder
    private func root(for tab: AdminTab) -> some View {
        switch tab {
        case .overview: AdminOverviewRootView()
        case .reports: ReportsRootView()
        case .verify: VerifyRootView()
        // Users and Settings are not specified in the Design Document.
        case .users: PlaceholderScreen(title: "Users")
        case .settings: PlaceholderScreen(title: "Settings", showsSwitchRole: true)
        }
    }
}

#Preview {
    AdminTabView()
        .environment(AppState())
        .environment(AdminStore())
        .environment(ExpertStore())
}
