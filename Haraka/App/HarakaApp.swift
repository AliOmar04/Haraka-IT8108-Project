import SwiftUI

@main struct HarakaApp: App {
    @State private var appState = AppState()
    /// Workout program, templates and history (Feature 4), shared by every Member tab.
    @State private var workoutStore = WorkoutStore()
    /// Group activities and the member's joins (Feature 5), shared by the map and details screens.
    @State private var groupActivityStore = GroupActivityStore()
    /// Friend challenges (Feature 10), shared by the list and the leaderboard.
    @State private var challengeStore = ChallengeStore()
    /// Clients, programs, workouts to review and sessions (Feature 13), shared by the coach's tabs.
    @State private var coachStore = CoachStore()

    init() {
        // Reads GoogleService-Info.plist and connects the app to the team's Firebase project.
        FirebaseSetup.configure()

        // UI tests start the app with `-sampleData`, so they use the in-memory sample services and
        // don't depend on the internet or on what is saved in the database.
        if !FirebaseSetup.usesSampleData {
            // The service asks for the signed-in member's id each time, so it follows sign-in.
            let state = AppState()
            _appState = State(initialValue: state)
            _groupActivityStore = State(initialValue: GroupActivityStore(
                service: FirestoreGroupActivityService(memberID: { state.currentUser?.id ?? "mock-member" })
            ))
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .environment(workoutStore)
                .environment(groupActivityStore)
                .environment(challengeStore)
                .environment(coachStore)
        }
    }
}
