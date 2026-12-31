@preconcurrency import FirebaseFirestore
import FirebaseAuth
import Foundation

/// The coach's workspace in Firestore (Feature 13), so a workout a member sends reaches the coach's
/// phone and the coach's feedback comes back, with a notification each way.
///
/// Layout in the database:
/// - `bookings/{bookingID}` (Feature 14): the coach's clients and sessions are the members with a
///   confirmed booking with the coach.
/// - `coachPrograms/{programID}`: a `CoachProgram` plus `coachID` and `coachName`. The members in
///   `assignedClientIDs` read it (Feature 4).
/// - `clientWorkouts/{workoutID}`: a `ClientWorkout` the member sent to their coach from Coach Feedback,
///   plus `coachID` and `clientName`. A form video is an address in Cloudinary. The coach adds `feedback` to it.
/// - `planReviews/{planID}`: a Haraka AI plan a member sent to their coach (`PlanReview`). Only the
///   coach changes its `status` to "approved".
///
/// A coach's id is their account id, as on the Schedule tab.
/// A member sees their own finished workouts (`members/{id}/workouts`) with what they shared.
/// The exercise library ships with the app. When nobody is signed in with Firebase (the Debug
/// role picker), everything stays on this phone, as before.
final class FirestoreCoachService: CoachService {
    private let sample: MockCoachService
    private let accountID: () -> String
    private let accountName: () -> String
    /// The coach the signed-in account is, or nil for a member.
    private let coachID: () -> Expert.ID?
    private let notifier: any NotificationSending
    private let timeout: Duration

    /// The member's workouts as last loaded, so the one the member picks can be sent whole.
    private var memberWorkouts: [ClientWorkout] = []

    private var database: Firestore { .firestore() }
    private var isSignedIn: Bool { Auth.auth().currentUser != nil }
    private var programsCollection: CollectionReference { database.collection("coachPrograms") }
    private var workoutsCollection: CollectionReference { database.collection("clientWorkouts") }
    private var bookingsCollection: CollectionReference { database.collection("bookings") }
    private var reviewsCollection: CollectionReference { database.collection("planReviews") }

    init(
        sample: MockCoachService = MockCoachService(),
        accountID: @escaping () -> String,
        accountName: @escaping () -> String,
        coachID: @escaping () -> Expert.ID?,
        notifier: any NotificationSending = FirestoreNotificationSender(),
        timeout: Duration = FirebaseSessionService.timeout
    ) {
        self.sample = sample
        self.accountID = accountID
        self.accountName = accountName
        self.coachID = coachID
        self.notifier = notifier
        self.timeout = timeout
    }

    /// The signed-in member, or the sample client in sample-data runs.
    var memberClientID: Client.ID {
        isSignedIn ? accountID() : CoachStore.demoMemberClientID
    }

    // MARK: Coach side

    /// The coach's confirmed sessions, from the bookings members made (Feature 14).
    private func confirmedBookings(of coachID: Expert.ID) async throws -> [Booking] {
        let query = bookingsCollection.whereField("expertID", isEqualTo: coachID)
        let snapshot = try await withDeadline(timeout) { try await query.getDocuments() }
        return snapshot.documents
            .compactMap { try? $0.data(as: Booking.self) }
            .filter { $0.status == .confirmed && !$0.memberID.isEmpty }
    }

    func clients() async throws -> [Client] {
        guard isSignedIn else { return try await sample.clients() }
        guard let coachID = coachID() else { return [] }
        var clients: [Client] = []
        var seen: Set<Client.ID> = []
        for booking in try await confirmedBookings(of: coachID).sorted(by: { $0.start < $1.start })
        where seen.insert(booking.memberID).inserted {
            clients.append(Client(id: booking.memberID, name: booking.memberName, goal: String(localized: "Booked through Haraka")))
        }
        return clients
    }

    func programs() async throws -> [CoachProgram] {
        guard isSignedIn else { return try await sample.programs() }
        guard let coachID = coachID() else { return [] }
        let query = programsCollection.whereField("coachID", isEqualTo: coachID)
        let snapshot = try await withDeadline(timeout) { try await query.getDocuments() }
        return snapshot.documents
            .compactMap { try? $0.data(as: CoachProgram.self) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func clientWorkouts() async throws -> [ClientWorkout] {
        guard isSignedIn else { return try await sample.clientWorkouts() }
        guard let coachID = coachID() else { return try await ownWorkouts() }
        let query = workoutsCollection.whereField("coachID", isEqualTo: coachID)
        let snapshot = try await withDeadline(timeout) { try await query.getDocuments() }
        return snapshot.documents
            .compactMap { try? $0.data(as: ClientWorkout.self) }
            .sorted { $0.workout.startedAt > $1.workout.startedAt }
    }

    func sessions() async throws -> [CoachSession] {
        guard isSignedIn else { return try await sample.sessions() }
        guard let coachID = coachID() else { return [] }
        return try await confirmedBookings(of: coachID)
            .map { CoachSession(id: $0.id, clientID: $0.memberID, start: $0.start, minutes: $0.minutes, mode: $0.mode) }
            .sorted { $0.start < $1.start }
    }

    func exerciseLibrary() async throws -> [Exercise] {
        try await sample.exerciseLibrary()
    }

    func save(_ program: CoachProgram) async throws {
        guard isSignedIn else { return try await sample.save(program) }
        guard let coachID = coachID() else { return }
        var fields = try Firestore.Encoder().encode(program)
        fields["coachID"] = coachID
        // Shown to the member on the "Continue program" card (Feature 4).
        fields["coachName"] = accountName()
        let reference = programsCollection.document(program.id.uuidString)
        // Who had it before, so a client taken off it loses their copy.
        let before = (try? await withDeadline(timeout) { try await reference.getDocument() })?
            .get("assignedClientIDs") as? [String] ?? []
        let saved = fields
        try await withDeadline(timeout) { try await reference.setData(saved) }

        // Each client also gets their own copy, in their account: their app reads it there, so it
        // never has to search every coach's programs (which the database rules can refuse).
        let programID = program.id.uuidString
        try await withDeadline(timeout) {
            for clientID in program.assignedClientIDs {
                try await self.assignedProgram(of: clientID).setData(saved)
            }
            for clientID in Set(before).subtracting(program.assignedClientIDs) {
                let copy = self.assignedProgram(of: clientID)
                let current = try? await copy.getDocument()
                if current?.get("id") as? String == programID { try await copy.delete() }
            }
        }
    }

    /// `members/{clientID}/assignedProgram/current`: the program the client follows (Feature 4).
    private func assignedProgram(of clientID: Client.ID) -> DocumentReference {
        database.collection("members").document(clientID).collection("assignedProgram").document("current")
    }

    func send(_ feedback: CoachFeedback, for workoutID: ClientWorkout.ID) async throws {
        guard isSignedIn else { return try await sample.send(feedback, for: workoutID) }
        let reference = workoutsCollection.document(workoutID.uuidString)
        let fields = try Firestore.Encoder().encode(feedback)
        try await withDeadline(timeout) { try await reference.updateData(["feedback": fields]) }

        let snapshot = try? await withDeadline(timeout) { try await reference.getDocument() }
        guard let workout = try? snapshot?.data(as: ClientWorkout.self) else { return }
        await notifier.send(AppNotification(
            kind: .coachFeedback,
            title: String(localized: "New feedback from your coach"),
            message: String(localized: "Your coach reviewed \(workout.workout.name). Open Train › Coach Feedback to read it."),
            date: .now
        ), to: .account(workout.clientID))
    }

    func nudge(_ clientID: Client.ID) async throws {
        guard isSignedIn else { return try await sample.nudge(clientID) }
        await notifier.send(AppNotification(
            kind: .reminder,
            title: String(localized: "Your coach checked in"),
            message: String(localized: "You missed some workouts this week. A short session today keeps you on track."),
            date: .now
        ), to: .account(clientID))
    }

    func planReviews() async throws -> [PlanReview] {
        guard isSignedIn else { return try await sample.planReviews() }
        guard let coachID = coachID() else { return [] }
        let query = reviewsCollection.whereField("coachID", isEqualTo: coachID)
        let snapshot = try await withDeadline(timeout) { try await query.getDocuments() }
        return snapshot.documents
            .compactMap { try? $0.data(as: PlanReview.self) }
            .sorted { $0.sentAt > $1.sentAt }
    }

    func approve(_ review: PlanReview) async throws {
        guard isSignedIn else { return try await sample.approve(review) }
        let reference = reviewsCollection.document(review.id.uuidString)
        try await withDeadline(timeout) {
            try await reference.updateData(["status": PlanReview.Status.approved.rawValue])
        }
        await notifier.send(AppNotification(
            kind: .coachFeedback,
            title: String(localized: "Your coach approved your plan"),
            message: String(localized: "\(accountName()) approved your Haraka AI week plan."),
            date: .now
        ), to: .account(review.memberID))
    }

    // MARK: Member side

    func sendPlan(_ plan: WeeklyPlan, to coachID: Expert.ID) async throws {
        guard isSignedIn else { return try await sample.sendPlan(plan, to: coachID) }
        let review = PlanReview(
            plan: plan, memberID: accountID(), memberName: accountName(), coachID: coachID, sentAt: .now
        )
        let fields = try Firestore.Encoder().encode(review)
        let reference = reviewsCollection.document(review.id.uuidString)
        try await withDeadline(timeout) { try await reference.setData(fields) }
        await notifier.send(AppNotification(
            kind: .coachFeedback,
            title: String(localized: "New plan to review"),
            message: String(localized: "\(accountName()) sent you their Haraka AI week plan. Open Clients to review it."),
            date: .now
        ), to: .expert(coachID))
    }

    func isPlanApproved(_ planID: UUID) async throws -> Bool {
        guard isSignedIn else { return try await sample.isPlanApproved(planID) }
        let reference = reviewsCollection.document(planID.uuidString)
        let snapshot = try await withDeadline(timeout) { try await reference.getDocument() }
        return snapshot.get("status") as? String == PlanReview.Status.approved.rawValue
    }

    /// The member's finished workouts, with the coach's feedback on those they shared.
    private func ownWorkouts() async throws -> [ClientWorkout] {
        let member = accountID()
        let history = database.collection("members").document(member).collection("workouts")
        let shared = workoutsCollection.whereField("clientID", isEqualTo: member)
        let (finished, sharedSnapshot) = try await withDeadline(timeout) {
            async let finished = history.getDocuments()
            async let sharedSnapshot = shared.getDocuments()
            return try await (finished, sharedSnapshot)
        }
        let sharedByID = Dictionary(
            sharedSnapshot.documents.compactMap { try? $0.data(as: ClientWorkout.self) }.map { ($0.id, $0) }
        ) { first, _ in first }
        memberWorkouts = finished.documents
            .compactMap { try? $0.data(as: CompletedWorkout.self) }
            .map { workout in
                sharedByID[workout.id] ?? ClientWorkout(
                    id: workout.id, clientID: member, workout: workout,
                    plannedSets: workout.completedSets, heartRate: []
                )
            }
            .sorted { $0.workout.startedAt > $1.workout.startedAt }
        return memberWorkouts
    }

    func checkHasCoach() async throws {
        if isSignedIn { _ = try await memberCoachID() }
    }

    /// Shares the workout, with its form video if there is one, with the member's coach and tells
    /// the coach, so they can review it.
    func share(_ workoutID: ClientWorkout.ID, video: FormVideo?) async throws {
        guard isSignedIn else { return try await sample.share(workoutID, video: video) }
        guard var workout = memberWorkouts.first(where: { $0.id == workoutID }) else { return }
        if let video { workout.attach(video) }
        let coach = try await memberCoachID()
        var fields = try Firestore.Encoder().encode(workout)
        // The coach's feedback, if any, stays: it is not in `fields` when merging.
        fields.removeValue(forKey: "feedback")
        fields["coachID"] = coach
        fields["clientName"] = accountName()
        try await withDeadline(timeout) {
            try await self.workoutsCollection.document(workoutID.uuidString).setData(fields, merge: true)
        }

        await notifier.send(AppNotification(
            kind: .coachFeedback,
            title: String(localized: "New workout to review"),
            message: video.map { String(localized: "\(accountName()) sent a form video of \($0.exercise) for you to review.") }
                ?? String(localized: "\(accountName()) sent \(workout.workout.name) for you to review."),
            date: .now
        ), to: .expert(coach))
    }

    /// The fitness coach of the member's latest confirmed session.
    private func memberCoachID() async throws -> Expert.ID {
        let query = bookingsCollection.whereField("memberID", isEqualTo: accountID())
        let snapshot = try await withDeadline(timeout) { try await query.getDocuments() }
        let experts = snapshot.documents
            .compactMap { try? $0.data(as: Booking.self) }
            .filter { $0.status == .confirmed }
            .sorted { $0.start > $1.start }
            .map(\.expertID)
        var checked: Set<Expert.ID> = []
        for id in experts where checked.insert(id).inserted {
            let account = database.collection("users").document(id)
            let user = try await withDeadline(timeout) { try await account.getDocument() }
            if user.get("role") as? String == UserRole.coach.rawValue { return id }
        }
        throw CoachServiceError.noCoach
    }
}
