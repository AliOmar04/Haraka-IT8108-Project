import Foundation

/// Why a member's workout could not reach a coach.
enum CoachServiceError: Error, Equatable {
    /// The member has no confirmed session with a fitness coach yet.
    case noCoach
}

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

    /// Throws `noCoach` when the member has no coach, so a video isn't uploaded for nobody.
    func checkHasCoach() async throws

    /// The member sends one of their finished workouts to their coach to review, with a
    /// form-check video if they filmed one.
    func share(_ workoutID: ClientWorkout.ID, video: FormVideo?) async throws

    /// Sends a reminder to a client who missed workouts.
    func nudge(_ clientID: Client.ID) async throws

    /// Haraka AI plans (Feature 2) members sent to this coach, newest first.
    func planReviews() async throws -> [PlanReview]

    /// The coach approves a plan, and the member is told.
    func approve(_ review: PlanReview) async throws

    /// The member sends their plan to a coach to approve.
    func sendPlan(_ plan: WeeklyPlan, to coachID: Expert.ID) async throws

    /// Whether the coach approved a plan this member sent.
    func isPlanApproved(_ planID: UUID) async throws -> Bool

    /// The client id of the signed-in member, for the member's side (Screen 13.4).
    var memberClientID: Client.ID { get }
}

extension CoachService {
    /// Sample data: the member demo role is the coach's client Fatima.
    var memberClientID: Client.ID { CoachStore.demoMemberClientID }

    func checkHasCoach() async throws {}
    func planReviews() async throws -> [PlanReview] { [] }
    func approve(_ review: PlanReview) async throws {}
    func sendPlan(_ plan: WeeklyPlan, to coachID: Expert.ID) async throws {}
    func isPlanApproved(_ planID: UUID) async throws -> Bool { false }
}
