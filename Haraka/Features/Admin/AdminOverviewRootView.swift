import SwiftUI

/// Admin › Overview tab root — Screen 15.1 Admin Overview · Feature F15 · Owner: Tariq.
/// Foundation placeholder: the feature owner replaces this view's body with the real screen.
/// The tab view wraps it in its own NavigationStack, so declare this feature's routes here.
struct AdminOverviewRootView: View {
    var body: some View {
        PlaceholderScreen(title: "Overview", screen: "15.1 Admin Overview", feature: "F15", owner: "Tariq")
    }
}

#Preview {
    NavigationStack {
        AdminOverviewRootView()
    }
    .environment(AppState())
}
