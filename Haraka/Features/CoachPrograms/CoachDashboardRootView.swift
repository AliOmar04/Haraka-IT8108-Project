import SwiftUI

/// Coach › Clients tab root — Screen 13.1 Coach Dashboard · Feature F13 · Owner: Tariq.
/// Foundation placeholder: the feature owner replaces this view's body with the real screen.
/// The tab view wraps it in its own NavigationStack, so declare this feature's routes here.
struct CoachDashboardRootView: View {
    var body: some View {
        PlaceholderScreen(title: "Clients", screen: "13.1 Coach Dashboard", feature: "F13", owner: "Tariq")
    }
}

#Preview {
    NavigationStack {
        CoachDashboardRootView()
    }
    .environment(AppState())
}
