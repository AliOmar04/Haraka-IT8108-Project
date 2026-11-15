import SwiftUI

/// Coach / Advisor › Messages tab root — Screen 12.1 Messages · Feature F12 · Owner: Khalid.
/// Foundation placeholder: the feature owner replaces this view's body with the real screen.
/// The tab view wraps it in its own NavigationStack, so declare this feature's routes here.
struct MessagesRootView: View {
    var body: some View {
        PlaceholderScreen(title: "Messages", screen: "12.1 Messages", feature: "F12", owner: "Khalid")
    }
}

#Preview {
    NavigationStack {
        MessagesRootView()
    }
    .environment(AppState())
}
