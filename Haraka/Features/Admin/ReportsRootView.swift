import SwiftUI

/// Admin › Reports tab root — Screen 15.2 Report queue · Feature F15 · Owner: Tariq.
/// Foundation placeholder: the feature owner replaces this view's body with the real screen.
/// The tab view wraps it in its own NavigationStack, so declare this feature's routes here.
struct ReportsRootView: View {
    var body: some View {
        PlaceholderScreen(title: "Reports", screen: "15.2 Report queue", feature: "F15", owner: "Tariq")
    }
}

#Preview {
    NavigationStack {
        ReportsRootView()
    }
    .environment(AppState())
}
