import SwiftUI

enum AdvisorTab: Hashable {
    case clients
    case mealPlans
    case messages
    case schedule
    case profile
}

/// Advisor tab bar: Clients · Meal Plans · Messages · Schedule · Profile.
/// Each tab owns its own NavigationStack, so its back stack survives tab switches.
struct AdvisorTabView: View {
    @State private var selection: AdvisorTab = .clients

    var body: some View {
        TabView(selection: $selection) {
            Tab("Clients", systemImage: "person.3", value: AdvisorTab.clients) {
                NavigationStack { AdvisorClientsRootView() }
            }
            .accessibilityIdentifier("tab.advisor.clients")

            Tab("Meal Plans", systemImage: "fork.knife", value: AdvisorTab.mealPlans) {
                NavigationStack { MealPlansRootView() }
            }
            .accessibilityIdentifier("tab.advisor.mealPlans")

            Tab("Messages", systemImage: "message", value: AdvisorTab.messages) {
                NavigationStack { MessagesRootView() }
            }
            .accessibilityIdentifier("tab.advisor.messages")

            Tab("Schedule", systemImage: "calendar", value: AdvisorTab.schedule) {
                // Not specified in the Design Document.
                NavigationStack { PlaceholderScreen(title: "Schedule") }
            }
            .accessibilityIdentifier("tab.advisor.schedule")

            Tab("Profile", systemImage: "person", value: AdvisorTab.profile) {
                // Not specified in the Design Document.
                NavigationStack { PlaceholderScreen(title: "Profile", showsSwitchRole: true) }
            }
            .accessibilityIdentifier("tab.advisor.profile")
        }
        .tint(.primaryAction)
    }
}

#Preview {
    AdvisorTabView()
        .environment(AppState())
}
