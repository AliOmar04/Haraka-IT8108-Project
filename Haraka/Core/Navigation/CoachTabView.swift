import SwiftUI

enum CoachTab: HarakaTab {
    case clients
    case programs
    case messages
    case schedule
    case profile

    var title: LocalizedStringResource {
        switch self {
        case .clients: "Clients"
        case .programs: "Programs"
        case .messages: "Messages"
        case .schedule: "Schedule"
        case .profile: "Profile"
        }
    }

    var systemImage: String {
        switch self {
        case .clients: "person.3"
        case .programs: "list.bullet"
        case .messages: "message"
        case .schedule: "calendar"
        case .profile: "person"
        }
    }

    var accessibilityIdentifier: String { "tab.coach.\(self)" }
}

/// Coach tab bar: Clients · Programs · Messages · Schedule · Profile.
/// Each tab owns its own NavigationStack, so its back stack survives tab switches.
struct CoachTabView: View {
    @State private var selection: CoachTab = .clients

    var body: some View {
        HarakaTabScaffold(selection: $selection) { tab in
            root(for: tab)
        }
    }

    @ViewBuilder
    private func root(for tab: CoachTab) -> some View {
        switch tab {
        case .clients: CoachDashboardRootView()
        case .programs: ProgramsRootView()
        case .messages: MessagesRootView()
        // Schedule and Profile are not specified in the Design Document.
        case .schedule: PlaceholderScreen(title: "Schedule")
        case .profile: PlaceholderScreen(title: "Profile", showsSwitchRole: true)
        }
    }
}

#Preview {
    CoachTabView()
        .environment(AppState())
}
