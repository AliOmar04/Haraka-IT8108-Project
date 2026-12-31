@preconcurrency import FirebaseFirestore
import Foundation

/// The Nutrition Advisor Hub in Firestore (Feature 8), shared by the advisor's phone and the member's.
///
/// Layout in the database:
/// - `nutritionClients/{memberID}`: the advisor this member chose (`advisorID`), `memberName` and
///   `since`. Only the member writes it, and it is what lets the advisor read the member's diary.
/// - `mealPlans/{planID}`: a plan, its `advisorID`, and `clientID` while it is assigned.
/// - `nutritionFeedback/{feedbackID}`: one message from `advisorID` to `clientID`.
///
/// A client's name, goals and privacy choice are read from `users/{memberID}`, so they are always current.
final class FirestoreAdvisorService: AdvisorService {

    private let database: Firestore
    private let userID: () -> String
    private let userName: () -> String
    private let timeout: Duration

    /// - Parameters:
    ///   - userID: the signed-in account, read each time it is needed (it changes on sign-in).
    ///   - timeout: how long to wait for the database before giving up (e.g. no internet).
    init(
        database: Firestore = .firestore(), userID: @escaping () -> String,
        userName: @escaping () -> String, timeout: Duration = .seconds(10)
    ) {
        self.database = database
        self.userID = userID
        self.userName = userName
        self.timeout = timeout
    }

    private var users: CollectionReference { database.collection("users") }
    private var links: CollectionReference { database.collection("nutritionClients") }
    private var mealPlans: CollectionReference { database.collection("mealPlans") }
    private var feedback: CollectionReference { database.collection("nutritionFeedback") }

    // MARK: For the advisor

    func clients() async throws -> [AdvisorClient] {
        let query = links.whereField("advisorID", isEqualTo: userID())
        let users = users
        return try await withDeadline(timeout) {
            var clients: [AdvisorClient] = []
            for link in try await query.getDocuments().documents {
                let user = try await users.document(link.documentID).getDocument()
                clients.append(Self.client(id: link.documentID, link: link.data(), user: user.data() ?? [:]))
            }
            return clients.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    /// Puts a client together from the link and the member's own `users` document.
    static func client(id: String, link: [String: Any], user: [String: Any]) -> AdvisorClient {
        let health = user["healthProfile"] as? [String: Any]
        let privacy = user["privacy"] as? [String: Any]
        return AdvisorClient(
            id: id,
            name: user["name"] as? String ?? link["memberName"] as? String ?? "Member",
            goals: (health?["goals"] as? [String] ?? []).compactMap(WellnessGoal.init(rawValue:)),
            since: (link["since"] as? Timestamp)?.dateValue() ?? .now,
            // Someone who never opened Privacy shares, like the default there.
            sharesMeals: privacy?["sharesProgressWithExperts"] as? Bool ?? PrivacySettings().sharesProgressWithExperts
        )
    }

    func plans() async throws -> [AdvisorMealPlan] {
        try await plans(in: mealPlans.whereField("advisorID", isEqualTo: userID()))
    }

    func sentFeedback() async throws -> [AdvisorFeedback] {
        try await feedback(in: feedback.whereField("advisorID", isEqualTo: userID()))
    }

    /// The plan's own id names the document, so a retry or an edit replaces it.
    func save(_ plan: AdvisorMealPlan) async throws {
        var plan = plan
        plan.advisorID = userID()
        let document = mealPlans.document(plan.id.uuidString)
        // Replaces the whole document, so `clientID` disappears when the plan is unassigned.
        let data = try Firestore.Encoder().encode(plan)
        try await withDeadline(timeout) { [data] in try await document.setData(data) }
    }

    func deletePlan(_ id: AdvisorMealPlan.ID) async throws {
        let document = mealPlans.document(id.uuidString)
        try await withDeadline(timeout) { try await document.delete() }
    }

    func send(_ message: AdvisorFeedback) async throws {
        var message = message
        message.advisorID = userID()
        let document = feedback.document(message.id.uuidString)
        let data = try Firestore.Encoder().encode(message)
        try await withDeadline(timeout) { [data] in try await document.setData(data) }
    }

    // MARK: For the member

    func advisors() async throws -> [NutritionAdvisor] {
        let query = users.whereField("role", isEqualTo: UserRole.advisor.rawValue).limit(to: 50)
        let me = userID()
        return try await withDeadline(timeout) {
            try await query.getDocuments().documents
                .filter { $0.documentID != me }
                .compactMap { Self.advisor(id: $0.documentID, user: $0.data()) }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    func myAdvisor() async throws -> NutritionAdvisor? {
        let document = links.document(userID())
        let users = users
        return try await withDeadline(timeout) {
            guard let advisorID = try await document.getDocument().get("advisorID") as? String else { return nil }
            // `nil` too when the advisor's account is gone, so the member can choose another one.
            return Self.advisor(id: advisorID, user: try await users.document(advisorID).getDocument().data() ?? [:])
        }
    }

    static func advisor(id: String, user: [String: Any]) -> NutritionAdvisor? {
        guard let name = user["name"] as? String else { return nil }
        return NutritionAdvisor(id: id, name: name, isVerified: user["verification"] as? String == "approved")
    }

    func choose(_ advisor: NutritionAdvisor) async throws {
        let document = links.document(userID())
        let fields: [String: Any] = [
            "advisorID": advisor.id, "memberName": userName(), "since": Timestamp(date: .now),
        ]
        try await withDeadline(timeout) { try await document.setData(fields) }
    }

    func leaveAdvisor() async throws {
        let document = links.document(userID())
        try await withDeadline(timeout) { try await document.delete() }
    }

    func updates(from advisorID: NutritionAdvisor.ID) async throws -> AdvisorUpdates {
        let member = userID()
        // Filtered by advisor on the phone: asking for both fields would need an extra index.
        let plans = try await plans(in: mealPlans.whereField("clientID", isEqualTo: member))
        let notes = try await feedback(in: feedback.whereField("clientID", isEqualTo: member))
        return AdvisorUpdates(
            plans: plans.filter { $0.advisorID == advisorID },
            feedback: notes.filter { $0.advisorID == advisorID }
        )
    }

    // MARK: Helpers

    // A document that doesn't match the model (e.g. edited by hand) is skipped, not fatal.

    private func plans(in query: Query) async throws -> [AdvisorMealPlan] {
        try await withDeadline(timeout) {
            try await query.getDocuments().documents
                .compactMap { try? $0.data(as: AdvisorMealPlan.self) }
                .sorted { $0.createdAt > $1.createdAt }
        }
    }

    private func feedback(in query: Query) async throws -> [AdvisorFeedback] {
        try await withDeadline(timeout) {
            try await query.getDocuments().documents
                .compactMap { try? $0.data(as: AdvisorFeedback.self) }
                .sorted { $0.date > $1.date }
        }
    }
}
