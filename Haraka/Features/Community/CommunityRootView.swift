import SwiftUI

/// Member › Community tab root — Screen 11.1 Community Feed · Feature F11 · Owner: Khalid.
/// Foundation placeholder: the feature owner replaces this view's body with the real screen.
/// The tab view wraps it in its own NavigationStack, so declare this feature's routes here.
struct CommunityRootView: View {
    var body: some View {
        PlaceholderScreen(title: "Community", screen: "11.1 Community Feed", feature: "F11", owner: "Khalid")
    }
}

#Preview {
    NavigationStack {
        CommunityRootView()
    }
    .environment(AppState())
}
