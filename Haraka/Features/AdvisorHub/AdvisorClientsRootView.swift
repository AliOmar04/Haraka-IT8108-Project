import SwiftUI

/// Advisor › Clients tab root — Screen 8.1 Advisor Clients · Feature F8 · Owner: Ali.
/// Foundation placeholder: the feature owner replaces this view's body with the real screen.
/// The tab view wraps it in its own NavigationStack, so declare this feature's routes here.
struct AdvisorClientsRootView: View {
    var body: some View {
        PlaceholderScreen(title: "Clients", screen: "8.1 Advisor Clients", feature: "F8", owner: "Ali")
    }
}

#Preview {
    NavigationStack {
        AdvisorClientsRootView()
    }
    .environment(AppState())
}
