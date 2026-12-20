import SwiftUI

/// Screens pushed inside the coach's Clients and Programs tabs (Feature 13), plus the screens of
/// other features they link to. Each tab root registers these once with `coachDestinations()`.
enum CoachRoute: Hashable {
    /// Screen 13.3 Client Workout Review.
    case workoutReview(ClientWorkout.ID)
    /// The full "Needs attention" list ("See all" on the dashboard).
    case attention
    /// The coach's program library (the Programs tab, also reachable from "My programs").
    case programs
    /// Screen 13.2 Program Builder for an existing program, optionally opened on a given week.
    case program(CoachProgram.ID, week: Int = 0)
    /// Screen 13.2 Program Builder for a new program.
    case newProgram
    /// Screen 13.5 Enrolled Clients: each client's progress, and removing a client from a program.
    case enrolledClients(CoachProgram.ID)
    /// Screen 2.2 AI Weekly Plan (Feature 2) for a client's AI plan.
    case aiPlan(clientName: String)
    /// Screen 12.2 chat with a client (Feature 12).
    case chat(ChatTarget)

    @ViewBuilder
    var screen: some View {
        switch self {
        case .workoutReview(let workoutID):
            ClientWorkoutReviewView(workoutID: workoutID)
        case .attention:
            AttentionListView()
        case .programs:
            ProgramLibraryView()
        case .program(let programID, let week):
            ProgramBuilderView(programID: programID, week: week)
        case .newProgram:
            ProgramBuilderView(programID: nil)
        case .enrolledClients(let programID):
            EnrolledClientsView(programID: programID)
        case .aiPlan(let clientName):
            PlaceholderScreen(title: "\(clientName)", screen: "2.2 AI Weekly Plan", feature: "F2", owner: "Naser")
        case .chat(let target):
            ChatRoomView(target: target)
        }
    }
}

extension View {
    /// Registers the coach's pushed screens. Apply once, on a tab's root view.
    func coachDestinations() -> some View {
        navigationDestination(for: CoachRoute.self) { route in
            route.screen
        }
    }
}
