import Foundation
import Observation

/// A nutrition advisor a member can share their diary with.
struct NutritionAdvisor: Identifiable, Hashable {
    let id: String
    let name: String
    /// An Admin has approved them (Feature 15).
    let isVerified: Bool
}

/// A member who chose the signed-in advisor.
struct AdvisorClient: Identifiable, Hashable {
    let id: String
    let name: String
    let goals: [WellnessGoal]
    /// When they chose the advisor.
    let since: Date
    /// The member's choice in Privacy. When it is off, the advisor can send plans and feedback but
    /// can't see the meals.
    var sharesMeals = true

    /// Chose the advisor in the last week.
    func isNew(at now: Date = .now) -> Bool {
        since > now.addingTimeInterval(-7 * 24 * 60 * 60)
    }

    var goalText: String {
        goals.isEmpty
            ? String(localized: "No goals added yet")
            // In the order of the goals screen, because a member's goals are saved without an order.
            : WellnessGoal.allCases.filter(goals.contains).map { String(localized: $0.title) }.formatted(.list(type: .and))
    }

    static let samples = [
        Self(id: "mock-member", name: "Naser", goals: [.eatHealthier], since: .now.addingTimeInterval(-60 * 24 * 60 * 60)),
        Self(id: "advisor-demo-mariam", name: "Mariam", goals: [.trainForRace], since: .now),
    ]
}

struct AdvisorFeedback: Identifiable, Codable, Equatable {
    var id = UUID()
    let clientID: String
    /// Filled in by the service: the signed-in advisor.
    var advisorID = ""
    let date: Date
    let text: String
}

struct AdvisorPlanItem: Identifiable, Codable, Equatable {
    var id = UUID()
    let day: Int
    let slot: NutritionMealSlot
    var serving: NutritionServing
}

/// A seven-day menu that repeats for a number of weeks.
struct AdvisorMealPlan: Identifiable, Codable, Equatable {
    var id = UUID()
    var name = ""
    var items: [AdvisorPlanItem] = []
    /// How long the client follows the plan. The seven days repeat every week.
    var weeks = 1
    /// Day 1 of the plan.
    var startDate = Calendar.current.startOfDay(for: .now)
    var clientID: String?
    /// Filled in by the service: the signed-in advisor.
    var advisorID = ""
    var createdAt = Date.now

    static let mealOrder: [NutritionMealSlot] = [.suhoor, .breakfast, .lunch, .dinner, .iftar, .snacks]
    static let weekRange = 1...12

    enum Progress: Equatable {
        case upcoming
        case week(Int)
        case finished
    }

    var scheduledDays: [Int] { Set(items.map(\.day)).sorted() }

    /// The last day of the plan.
    var endDate: Date {
        Calendar.current.date(byAdding: .day, value: weeks * 7 - 1, to: startDate) ?? startDate
    }

    func progress(on date: Date = .now, calendar: Calendar = .current) -> Progress {
        let start = calendar.startOfDay(for: startDate)
        let days = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: date)).day ?? 0
        if days < 0 { return .upcoming }
        return days < weeks * 7 ? .week(days / 7 + 1) : .finished
    }

    func items(on day: Int, in slot: NutritionMealSlot) -> [AdvisorPlanItem] {
        items.filter { $0.day == day && $0.slot == slot }
    }

    /// A new draft with the same foods and duration, for another client.
    func duplicate() -> Self {
        Self(name: String(localized: "\(name) (Copy)"), items: items, weeks: weeks)
    }
}

/// What an advisor sent to a member.
struct AdvisorUpdates: Equatable {
    var plans: [AdvisorMealPlan] = []
    var feedback: [AdvisorFeedback] = []
}

/// One client's last seven days, for the advisor's review.
struct ClientDiary {
    var entries: [NutritionEntry] = []
    var targets = NutritionTargets.standard

    func calories(on date: Date) -> Double {
        entries.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
            .reduce(0) { $0 + $1.serving.values.calories }
    }
}

/// The advisor's clients, meal plans and feedback (Feature 8). Created in `HarakaApp` and injected with
/// `.environment(_:)`. The member's side is `MemberAdvisorStore`.
@Observable
final class AdvisorHubStore {
    private(set) var clients: [AdvisorClient] = []
    /// Newest first.
    private(set) var plans: [AdvisorMealPlan] = []
    /// Newest first.
    private(set) var feedback: [AdvisorFeedback] = []
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false

    @ObservationIgnored private let service: any AdvisorService
    @ObservationIgnored private let nutrition: any NutritionService

    init(service: any AdvisorService = MockAdvisorService(), nutrition: any NutritionService = MockNutritionService()) {
        self.service = service
        self.nutrition = nutrition
    }

    /// Loads everything from the service. Safe to call again, e.g. to retry or to see new clients.
    func load() async {
        do {
            clients = try await service.clients()
            plans = try await service.plans()
            feedback = try await service.sentFeedback()
            didFailToLoad = false
        } catch {
            didFailToLoad = true
        }
        hasLoaded = true
    }

    func feedback(for clientID: AdvisorClient.ID) -> [AdvisorFeedback] {
        feedback.filter { $0.clientID == clientID }
    }

    /// The client has been here for a while and got no feedback in the last week.
    func needsReview(_ client: AdvisorClient, at now: Date = .now) -> Bool {
        guard !client.isNew(at: now) else { return false }
        let weekAgo = now.addingTimeInterval(-7 * 24 * 60 * 60)
        return !feedback(for: client.id).contains { $0.date > weekAgo }
    }

    /// The client who follows this plan, or `nil` for a draft or when the client left.
    func client(of plan: AdvisorMealPlan) -> AdvisorClient? {
        clients.first { $0.id == plan.clientID }
    }

    /// The client's last seven days, including today.
    func diary(for client: AdvisorClient) async throws -> ClientDiary {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let start = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        return ClientDiary(
            entries: try await nutrition.entries(of: client.id, from: start, to: .distantFuture),
            targets: try await nutrition.profile(of: client.id).dailyTargets
        )
    }

    /// Sends feedback. `id` names the message, so sending again after a failure can't send it twice.
    func sendFeedback(_ text: String, to client: AdvisorClient, id: UUID = UUID()) async throws {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let message = AdvisorFeedback(id: id, clientID: client.id, date: .now, text: text)
        try await service.send(message)
        feedback.removeAll { $0.id == id }
        feedback.insert(message, at: 0)
    }

    func save(_ plan: AdvisorMealPlan) async throws {
        try await service.save(plan)
        if let index = plans.firstIndex(where: { $0.id == plan.id }) {
            plans[index] = plan
        } else {
            plans.insert(plan, at: 0)
        }
    }

    func deletePlan(id: AdvisorMealPlan.ID) async throws {
        try await service.deletePlan(id)
        plans.removeAll { $0.id == id }
    }
}
