@preconcurrency import FirebaseFirestore
import FirebaseAuth
import Foundation

/// The coach's workspace in Firestore (Feature 13), so a member's form video reaches the coach's
/// phone and the coach's feedback comes back, with a notification each way.
///
/// Layout in the database:
/// - `bookings/{bookingID}` (Feature 14): the coach's clients and sessions are the members with a
///   confirmed booking with the coach.
/// - `coachPrograms/{programID}`: a `CoachProgram` plus `coachID`.
/// - `clientWorkouts/{workoutID}`: a `ClientWorkout` the member shared with their coach by sending a
///   form video, plus `coachID` and `clientName`. The coach adds `feedback` to it.
///
/// A coach account acts as the sample coach (`ExpertStore.demoCoachID`), as on the Schedule tab.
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

    /// The member's workouts as last loaded, so a form video can share the whole workout.
    private var memberWorkouts: [ClientWorkout] = []

    private var database: Firestore { .firestore() }
    private var isSignedIn: Bool { Auth.auth().currentUser != nil }
    private var programsCollection: CollectionReference { database.collection("coachPrograms") }
    private var workoutsCollection: CollectionReference { database.collection("clientWorkouts") }
    private var bookingsCollection: CollectionReference { database.collection("bookings") }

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
        try await withDeadline(timeout) { try await self.programsCollection.document(program.id.uuidString).setData(fields) }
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

    // MARK: Member side

    /// The member's finished workouts, with the form video and feedback of those they shared.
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

    /// Shares the workout with the member's coach, with the video, and tells the coach.
    func attachFormVideo(_ url: URL, exercise: String, to workoutID: ClientWorkout.ID) async throws {
        guard isSignedIn else { return try await sample.attachFormVideo(url, exercise: exercise, to: workoutID) }
        guard var workout = memberWorkouts.first(where: { $0.id == workoutID }) else { return }
        workout.formVideoURL = url
        workout.formVideoExercise = exercise
        let coach = try await memberCoachID()
        var fields = try Firestore.Encoder().encode(workout)
        // The coach's feedback, if any, stays: it is not in `fields` when merging.
        fields.removeValue(forKey: "feedback")
        fields["coachID"] = coach
        fields["clientName"] = accountName()
        try await withDeadline(timeout) {
            try await self.workoutsCollection.document(workoutID.uuidString).setData(fields, merge: true)
        }
        if let index = memberWorkouts.firstIndex(where: { $0.id == workoutID }) { memberWorkouts[index] = workout }

        await notifier.send(AppNotification(
            kind: .coachFeedback,
            title: String(localized: "New form video"),
            message: String(localized: "\(accountName()) sent a video of \(exercise) to review."),
            date: .now
        ), to: .expert(coach))
    }

    /// The fitness coach of the member's confirmed sessions. Every coach account acts as the sample
    /// coach, so that is the coach when the member hasn't booked one yet.
    private func memberCoachID() async throws -> Expert.ID {
        let query = bookingsCollection.whereField("memberID", isEqualTo: accountID())
        let snapshot = try await withDeadline(timeout) { try await query.getDocuments() }
        let coaches = Set(try await MockExpertService().experts().filter { $0.kind == .fitnessCoach }.map(\.id))
        return snapshot.documents
            .compactMap { try? $0.data(as: Booking.self) }
            .filter { $0.status == .confirmed && coaches.contains($0.expertID) }
            .max { $0.start < $1.start }?
            .expertID ?? ExpertStore.demoCoachID
    }
}
