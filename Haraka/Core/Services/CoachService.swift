import Foundation

/// Data for the coach's workspace (Feature 13). `CoachStore` depends on this protocol, so the
/// sample-data mock can later be replaced by Firebase without changing the screens.
protocol CoachService {
    /// The coach's clients.
    func clients() async throws -> [Client]

    /// The coach's programs, drafts included.
    func programs() async throws -> [CoachProgram]

    /// Completed client workouts, reviewed or not.
    func clientWorkouts() async throws -> [ClientWorkout]

    /// Sessions on the coach's schedule.
    func sessions() async throws -> [CoachSession]

    /// Exercises a coach can add to a program.
    func exerciseLibrary() async throws -> [Exercise]

    /// Creates or updates a program.
    func save(_ program: CoachProgram) async throws

    /// Stores feedback on a client workout (delivered to the client's notifications later).
    func send(_ feedback: CoachFeedback, for workoutID: ClientWorkout.ID) async throws

    /// Saves the form-check video a client uploaded for one of their workouts.
    func attachFormVideo(_ url: URL, exercise: String, to workoutID: ClientWorkout.ID) async throws

    /// Sends a reminder to a client who missed workouts.
    func nudge(_ clientID: Client.ID) async throws

    /// The client id of the signed-in member, for the member's side (Screen 13.4).
    var memberClientID: Client.ID { get }
}

extension CoachService {
    /// Sample data: the member demo role is the coach's client Fatima.
    var memberClientID: Client.ID { CoachStore.demoMemberClientID }
}
