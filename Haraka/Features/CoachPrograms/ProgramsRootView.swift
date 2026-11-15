import SwiftUI

/// Coach › Programs tab root — Screen 13.2 Program library · Feature F13 · Owner: Tariq.
/// Foundation placeholder: the feature owner replaces this view's body with the real screen.
/// The tab view wraps it in its own NavigationStack, so declare this feature's routes here.
struct ProgramsRootView: View {
    var body: some View {
        PlaceholderScreen(title: "Programs", screen: "13.2 Program library", feature: "F13", owner: "Tariq")
    }
}

#Preview {
    NavigationStack {
        ProgramsRootView()
    }
    .environment(AppState())
}
