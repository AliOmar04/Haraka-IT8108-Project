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
    @Environment(AdminStore.self) private var admin
    @Environment(ExpertStore.self) private var experts

    @State private var selection: AdminTab = .overview

    var body: some View {
        HarakaTabScaffold(selection: $selection) { tab in
            root(for: tab)
        }
        .task {
            // Approving an expert gives them the verified badge in Find an Expert (Feature 14).
            if !experts.hasLoaded { await experts.load() }
            admin.onExpertDecision = { expertID, isApproved in
                experts.setVerified(expertID, isApproved)
            }
        }
        // A new report or applicant appears without reopening the app (real accounts only).
        .task { await admin.listen() }
    }

    @ViewBuilder
    private func root(for tab: AdminTab) -> some View {
        switch tab {
        case .overview: AdminOverviewRootView()
        case .reports: ReportsRootView()
        case .verify: VerifyRootView()
        case .users: AdminUsersRootView()
        case .settings: StaffProfileView(role: .admin)
        }
    }
}

#Preview {
    AdminTabView()
        .environment(AppState())
        .environment(AdminStore())
        .environment(ExpertStore())
}
