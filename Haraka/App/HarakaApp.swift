import SwiftUI

@main struct HarakaApp: App {
    @State private var appState = AppState()
    /// Workout program, templates and history (Feature 4), shared by every Member tab.
    @State private var workoutStore = WorkoutStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .environment(workoutStore)
        }
    }
}
