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

    var symbol: AppSymbol {
        switch self {
        case .clients: .people
        case .programs: .programs
        case .messages: .messages
        case .schedule: .schedule
        case .profile: .profile
        }
    }

    var accessibilityIdentifier: String { "tab.coach.\(self)" }
}

/// Coach tab bar: Clients · Programs · Messages · Schedule · Profile.
/// Each tab owns its own NavigationStack, so its back stack survives tab switches.
struct CoachTabView: View {
    @Environment(AppState.self) private var appState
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
        case .schedule: ExpertScheduleView(expertID: ExpertStore.expertID(for: appState.currentUser) ?? ExpertStore.demoCoachID)
        case .profile: StaffProfileView(role: .coach)
        }
    }
}

#Preview {
    CoachTabView()
        .environment(AppState())
        .environment(CoachStore())
        .environment(ExpertStore())
}
