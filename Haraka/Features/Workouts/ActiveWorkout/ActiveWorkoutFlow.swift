import SwiftUI

/// The full-screen flow for one workout: Active Workout (4.2), then Workout Summary (4.3).
/// Presented with `fullScreenCover` from the Train Hub, so the tab bar is hidden while training.
struct ActiveWorkoutFlow: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var session: ActiveWorkoutViewModel
    /// Set when the member ends the workout; switches the flow to the Summary.
    @State private var finished: CompletedWorkout?

    init(plan: WorkoutPlan) {
        _session = State(initialValue: ActiveWorkoutViewModel(plan: plan))
    }

    var body: some View {
        NavigationStack {
            if let finished {
                WorkoutSummaryView(workout: finished) { workout in
                    try await store.save(workout)
                    dismiss()
                } onClose: {
                    dismiss()
                }
                .transition(.opacity)
            } else {
                ActiveWorkoutView(session: session) {
                    withAnimation {
                        finished = session.finish(at: .now, previousBest: store.bestWeights)
                    }
                } onDiscard: {
                    dismiss()
                }
            }
        }
    }
}
