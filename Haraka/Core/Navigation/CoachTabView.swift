import SwiftUI

enum CoachTab: Hashable {
    case clients
    case programs
    case messages
    case schedule
    case profile
}

/// Coach tab bar: Clients · Programs · Messages · Schedule · Profile.
/// Each tab owns its own NavigationStack, so its back stack survives tab switches.
struct CoachTabView: View {
    @State private var selection: CoachTab = .clients

    var body: some View {
        TabView(selection: $selection) {
            Tab("Clients", systemImage: "person.3", value: CoachTab.clients) {
                NavigationStack { CoachDashboardRootView() }
            }
            .accessibilityIdentifier("tab.coach.clients")

            Tab("Programs", systemImage: "list.bullet", value: CoachTab.programs) {
                NavigationStack { ProgramsRootView() }
            }
            .accessibilityIdentifier("tab.coach.programs")

            Tab("Messages", systemImage: "message", value: CoachTab.messages) {
                NavigationStack { MessagesRootView() }
            }
            .accessibilityIdentifier("tab.coach.messages")

            Tab("Schedule", systemImage: "calendar", value: CoachTab.schedule) {
                // Not specified in the Design Document.
                NavigationStack { PlaceholderScreen(title: "Schedule") }
            }
            .accessibilityIdentifier("tab.coach.schedule")

            Tab("Profile", systemImage: "person", value: CoachTab.profile) {
                // Not specified in the Design Document.
                NavigationStack { PlaceholderScreen(title: "Profile", showsSwitchRole: true) }
            }
            .accessibilityIdentifier("tab.coach.profile")
        }
        .tint(.primaryAction)
    }
}

#Preview {
    CoachTabView()
        .environment(AppState())
}
