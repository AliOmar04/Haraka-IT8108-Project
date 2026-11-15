import SwiftUI

enum MemberTab: HarakaTab {
    case home
    case train
    case nutrition
    case community
    case profile

    var title: LocalizedStringResource {
        switch self {
        case .home: "Home"
        case .train: "Train"
        case .nutrition: "Nutrition"
        case .community: "Community"
        case .profile: "Profile"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .train: "dumbbell"
        case .nutrition: "fork.knife"
        case .community: "person.2"
        case .profile: "person"
        }
    }

    var accessibilityIdentifier: String { "tab.member.\(self)" }
}

/// Member tab bar: Home · Train · Nutrition · Community · Profile, plus the separate orange
/// `+` (Quick Log) button. Each tab owns its own NavigationStack, so its back stack survives
/// tab switches. Quick Log opens as a sheet over whichever tab is showing.
struct MemberTabView: View {
    @State private var selection: MemberTab = .home
    @State private var isQuickLogPresented = false

    var body: some View {
        HarakaTabScaffold(selection: $selection) { tab in
            root(for: tab)
        } trailing: {
            QuickLogButton {
                isQuickLogPresented = true
            }
        }
        .sheet(isPresented: $isQuickLogPresented) {
            QuickLogSheet()
        }
    }

    @ViewBuilder
    private func root(for tab: MemberTab) -> some View {
        switch tab {
        case .home: HomeRootView()
        case .train: TrainRootView()
        case .nutrition: NutritionRootView()
        case .community: CommunityRootView()
        case .profile: ProfileRootView()
        }
    }
}

/// Orange filled circle with a white `+`, beside the tab bar (Member only).
private struct QuickLogButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            label
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Quick Log")
        .accessibilityIdentifier("quickLog.button")
        .accessibilityShowsLargeContentViewer()
    }

    private var label: some View {
        Image(systemName: "plus")
            .font(.title2.weight(.semibold))
            .foregroundStyle(.textOnAction)
            .frame(width: Size.quickLogButton, height: Size.quickLogButton)
            .background(.primaryAction, in: .circle)
            .shadow(color: .igniteStrong.opacity(0.35), radius: 12, y: 6)
    }
}

#Preview {
    MemberTabView()
        .environment(AppState())
}
