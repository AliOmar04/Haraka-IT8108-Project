import Foundation
import Observation

/// Shared data for the coach's workspace (Feature 13): clients, programs, workouts to review and
/// sessions. Created once in `HarakaApp` and injected with `.environment(_:)`, so the Clients and
/// Programs tabs see the same programs and the same review state.
@Observable
final class CoachStore {
    private(set) var clients: [Client] = []
    private(set) var programs: [CoachProgram] = []
    /// Completed client workouts, newest first.
    private(set) var clientWorkouts: [ClientWorkout] = []
    /// Sessions in start order.
    private(set) var sessions: [CoachSession] = []
    private(set) var exerciseLibrary: [Exercise] = []
    /// Clients nudged this session; their "missed workouts" task is done.
    private(set) var nudgedClientIDs: Set<Client.ID> = []
    /// Haraka AI plans clients sent for approval, newest first.
    private(set) var planReviews: [PlanReview] = []
    /// Clients whose sample plan was approved this session, so loading again doesn't bring it back.
    @ObservationIgnored private var approvedSampleClientIDs: Set<Client.ID> = []
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false

    @ObservationIgnored private let service: any CoachService
    @ObservationIgnored private let now: () -> Date

    /// - Parameters:
    ///   - service: where the data comes from.
    ///   - now: the current time, injectable so tests can pin "today" and "next session".
    init(service: any CoachService = MockCoachService(), now: @escaping () -> Date = { .now }) {
        self.service = service
        self.now = now
    }

    /// Loads everything from the service. Safe to call again, e.g. to retry after a failure.
    func load() async {
        do {
            let loaded = try await service.clients()
            // The rest of the workspace still opens when the plans can't be read.
            planReviews = (try? await service.planReviews()) ?? []
            clients = withPlans(loaded)
            programs = try await service.programs()
            clientWorkouts = try await service.clientWorkouts()
            sessions = try await service.sessions()
            exerciseLibrary = try await service.exerciseLibrary()
            didFailToLoad = false
        } catch {
            didFailToLoad = true
        }
        hasLoaded = true
    }

    /// Marks the clients whose newest plan waits for approval. Someone who sent a plan before their
    /// session was accepted is listed too, so their plan is not lost.
    private func withPlans(_ loaded: [Client]) -> [Client] {
        var result = loaded
        for index in result.indices where approvedSampleClientIDs.contains(result[index].id) {
            result[index].hasAIPlanToReview = false
        }
        var seen: Set<Client.ID> = []
        for review in planReviews where seen.insert(review.memberID).inserted && review.status == .sent {
            if let index = result.firstIndex(where: { $0.id == review.memberID }) {
                result[index].hasAIPlanToReview = true
            } else {
                result.append(Client(
                    id: review.memberID, name: review.memberName,
                    goal: String(localized: "Sent you a plan"), hasAIPlanToReview: true
                ))
            }
        }
        return result
    }

    // MARK: Lookups

    /// The newest plan a client sent, or nil when they haven't sent one.
    func planReview(for clientID: Client.ID) -> PlanReview? {
        planReviews.first { $0.memberID == clientID }
    }

    func client(id: Client.ID) -> Client? {
        clients.first { $0.id == id }
    }

    func program(id: CoachProgram.ID) -> CoachProgram? {
        programs.first { $0.id == id }
    }

    func clientWorkout(id: ClientWorkout.ID) -> ClientWorkout? {
        clientWorkouts.first { $0.id == id }
    }

    /// The program a client is enrolled in, if any.
    func program(for clientID: Client.ID) -> CoachProgram? {
        programs.first { $0.assignedClientIDs.contains(clientID) }
    }

    // MARK: Member side (Screen 13.4)

    /// The client the member demo role is in sample-data runs: the coach's client Fatima.
    static let demoMemberClientID = SampleCoaching.fatima.id

    /// The client the signed-in member is: their account with Firebase, Fatima with sample data.
    var memberClientID: Client.ID { service.memberClientID }

    /// The member's own completed workouts that their coach can review, newest first.
    func workouts(forMember clientID: Client.ID) -> [ClientWorkout] {
        clientWorkouts.filter { $0.clientID == clientID }
    }

    /// Feedback the coach sent to this member, newest first.
    func feedback(forMember clientID: Client.ID) -> [(workout: ClientWorkout, feedback: CoachFeedback)] {
        workouts(forMember: clientID)
            .compactMap { workout in workout.feedback.map { (workout, $0) } }
            .sorted { $0.feedback.sentAt > $1.feedback.sentAt }
    }

    /// The member sends a finished workout to their coach to review.
    func share(_ workoutID: ClientWorkout.ID) async throws {
        try await service.share(workoutID, video: nil)
    }

    /// The same with a form-check video: the file goes to Cloudinary first, then its address is
    /// saved on the workout.
    func share(
        _ workoutID: ClientWorkout.ID, video data: Data, of exercise: String,
        uploads: (any MediaUploadService)? = nil
    ) async throws {
        try await service.checkHasCoach()
        let uploads = uploads ?? MediaUploads.makeService()
        let uploaded = try await uploads.upload(data, kind: .video, filename: "form-\(workoutID).mp4")
        let video = FormVideo(url: uploaded.url, exercise: exercise, sentAt: now())
        try await service.share(workoutID, video: video)
        if let index = clientWorkouts.firstIndex(where: { $0.id == workoutID }) { clientWorkouts[index].attach(video) }
    }

    /// The member sends their Haraka AI plan to a coach to approve (Screen 2.2).
    func sendPlan(_ plan: WeeklyPlan, to coachID: Expert.ID) async throws {
        try await service.sendPlan(plan, to: coachID)
    }

    /// Whether the coach approved a plan the member sent. False when it can't be checked.
    func isPlanApproved(_ planID: UUID) async -> Bool {
        (try? await service.isPlanApproved(planID)) ?? false
    }

    // MARK: Dashboard (Screen 13.1)

    var activeClientCount: Int { clients.count }

    /// Workouts not yet reviewed plus AI plans waiting for approval.
    var toReviewCount: Int {
        clientWorkouts.filter { !$0.isReviewed }.count + clients.filter(\.hasAIPlanToReview).count
    }

    var sessionsToday: [CoachSession] {
        let today = now()
        return sessions.filter { Calendar.current.isDate($0.start, inSameDayAs: today) }
    }

    /// The next session that hasn't started yet.
    var nextSession: CoachSession? {
        let current = now()
        return sessions.first { $0.start > current }
    }

    /// Number of clients enrolled across all programs.
    var enrolledClientCount: Int {
        programs.reduce(0) { $0 + $1.assignedClientIDs.count }
    }

    /// Client situations turned into tasks, most urgent first: clients who missed workouts, then
    /// AI plans to approve, then workouts to review.
    var attentionItems: [AttentionItem] {
        let reviews = clientWorkouts.filter { !$0.isReviewed }.compactMap { workout in
            client(id: workout.clientID).map {
                AttentionItem(
                    client: $0, kind: .reviewWorkout(workout.id),
                    detail: workout.formVideoExercise ?? workout.workout.name,
                    hasFormVideo: workout.formVideoURL != nil
                )
            }
        }
        let missed = clients
            .filter { $0.missedWorkoutsThisWeek > 0 && !nudgedClientIDs.contains($0.id) }
            .map { AttentionItem(client: $0, kind: .missedWorkouts($0.missedWorkoutsThisWeek), detail: "") }
        let aiPlans = clients
            .filter(\.hasAIPlanToReview)
            .map { AttentionItem(client: $0, kind: .aiPlan, detail: "") }
        return missed + aiPlans + reviews
    }

    // MARK: Actions

    /// Approves a client's AI Weekly Plan (Feature 2), which takes it off the "Needs attention" list.
    func approveAIPlan(for clientID: Client.ID) async throws {
        if let review = planReview(for: clientID) {
            try await service.approve(review)
            if let index = planReviews.firstIndex(where: { $0.id == review.id }) { planReviews[index].status = .approved }
        } else {
            approvedSampleClientIDs.insert(clientID)
        }
        guard let index = clients.firstIndex(where: { $0.id == clientID }) else { return }
        clients[index].hasAIPlanToReview = false
    }

    /// Saves a new or edited program and keeps the library in sync.
    func save(_ program: CoachProgram) async throws {
        try await service.save(program)
        if let index = programs.firstIndex(where: { $0.id == program.id }) {
            programs[index] = program
        } else {
            programs.append(program)
        }
    }

    /// Enrols clients in a program and saves it. A client is in one program at a time, so they
    /// are removed from any other program they were in.
    func assign(_ program: CoachProgram, to clientIDs: Set<Client.ID>) async throws {
        var assigned = program
        assigned.assignedClientIDs = clients.map(\.id).filter(clientIDs.contains)
        for other in programs where other.id != program.id && other.assignedClientIDs.contains(where: clientIDs.contains) {
            var updated = other
            updated.assignedClientIDs.removeAll(where: clientIDs.contains)
            try await save(updated)
        }
        try await save(assigned)
    }

    /// Takes a client off their program. The program stays in the library (as a draft if nobody
    /// else is enrolled), and the client keeps their workout history.
    func unassign(_ clientID: Client.ID) async throws {
        guard var program = program(for: clientID) else { return }
        program.assignedClientIDs.removeAll { $0 == clientID }
        try await save(program)
    }

    /// How far a client has got: workouts they completed and sets done compared with the sets
    /// their program planned for those workouts.
    func progress(for clientID: Client.ID) -> ClientProgress {
        let workouts = clientWorkouts.filter { $0.clientID == clientID }
        return ClientProgress(
            workouts: workouts.count,
            reviewed: workouts.filter(\.isReviewed).count,
            completedSets: workouts.reduce(0) { $0 + $1.workout.completedSets },
            plannedSets: workouts.reduce(0) { $0 + $1.plannedSets }
        )
    }

    /// Sends feedback on a client workout, which takes it off the "Needs attention" list.
    func sendFeedback(cues: Set<FeedbackCue>, message: String, for workoutID: ClientWorkout.ID) async throws {
        guard CoachFeedback.canSend(cues: cues, message: message),
              let index = clientWorkouts.firstIndex(where: { $0.id == workoutID }) else { return }
        let feedback = CoachFeedback(
            // Keep the order the chips appear in, not the order they were tapped.
            cues: FeedbackCue.allCases.filter(cues.contains),
            message: message.trimmingCharacters(in: .whitespacesAndNewlines),
            sentAt: now()
        )
        try await service.send(feedback, for: workoutID)
        clientWorkouts[index].feedback = feedback
    }

    /// Reminds a client who missed workouts, which takes them off the "Needs attention" list.
    func nudge(_ clientID: Client.ID) async throws {
        try await service.nudge(clientID)
        nudgedClientIDs.insert(clientID)
    }
}
