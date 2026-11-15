import SwiftUI

/// Member › Home tab root — Screen 3.1 Home · Feature F3 · Owner: Naser.
/// Foundation placeholder: the feature owner replaces this view's body with the real screen.
/// The tab view wraps it in its own NavigationStack, so declare this feature's routes here.
struct HomeRootView: View {
    var body: some View {
        PlaceholderScreen(title: "Home", screen: "3.1 Home", feature: "F3", owner: "Naser")
    }
}

#Preview {
    NavigationStack {
        HomeRootView()
    }
    .environment(AppState())
}
