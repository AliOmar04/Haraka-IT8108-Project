import SwiftUI

enum AdvisorTab: HarakaTab {
    case clients
    case mealPlans
    case messages
    case schedule
    case profile

    var title: LocalizedStringResource {
        switch self {
        case .clients: "Clients"
        case .mealPlans: "Meal Plans"
        case .messages: "Messages"
        case .schedule: "Schedule"
        case .profile: "Profile"
        }
    }

    var symbol: AppSymbol {
        switch self {
        case .clients: .people
        case .mealPlans: .food
        case .messages: .messages
        case .schedule: .schedule
        case .profile: .profile
        }
    }

    var accessibilityIdentifier: String { "tab.advisor.\(self)" }
}

/// Advisor tab bar: Clients · Meal Plans · Messages · Schedule · Profile.
/// Each tab owns its own NavigationStack, so its back stack survives tab switches.
struct AdvisorTabView: View {
    @State private var selection: AdvisorTab = .clients
    @State private var advisorHub: AdvisorHubStore

    init(service: any HarakaSnapshotService = MockSnapshotService()) {
        _advisorHub = State(initialValue: AdvisorHubStore(service: service))
    }

    var body: some View {
        HarakaTabScaffold(selection: $selection) { tab in
            root(for: tab)
        }
    }

    @ViewBuilder
    private func root(for tab: AdvisorTab) -> some View {
        switch tab {
        case .clients: AdvisorClientsRootView(store: advisorHub)
        case .mealPlans: MealPlansRootView(store: advisorHub)
        case .messages: MessagesRootView()
        // Profile is not specified in the Design Document.
        case .schedule: ExpertScheduleView(expertID: ExpertStore.demoAdvisorID)
        case .profile: PlaceholderScreen(title: "Profile", showsSwitchRole: true)
        }
    }
}

#Preview {
    AdvisorTabView()
        .environment(AppState())
        .environment(ExpertStore())
}
