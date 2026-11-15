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

    var systemImage: String {
        switch self {
        case .clients: "person.3"
        case .mealPlans: "fork.knife"
        case .messages: "message"
        case .schedule: "calendar"
        case .profile: "person"
        }
    }

    var accessibilityIdentifier: String { "tab.advisor.\(self)" }
}

/// Advisor tab bar: Clients · Meal Plans · Messages · Schedule · Profile.
/// Each tab owns its own NavigationStack, so its back stack survives tab switches.
struct AdvisorTabView: View {
    @State private var selection: AdvisorTab = .clients

    var body: some View {
        HarakaTabScaffold(selection: $selection) { tab in
            root(for: tab)
        }
    }

    @ViewBuilder
    private func root(for tab: AdvisorTab) -> some View {
        switch tab {
        case .clients: AdvisorClientsRootView()
        case .mealPlans: MealPlansRootView()
        case .messages: MessagesRootView()
        // Schedule and Profile are not specified in the Design Document.
        case .schedule: PlaceholderScreen(title: "Schedule")
        case .profile: PlaceholderScreen(title: "Profile", showsSwitchRole: true)
        }
    }
}

#Preview {
    AdvisorTabView()
        .environment(AppState())
}
