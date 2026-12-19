import Foundation
import Observation

struct AdvisorClient: Identifiable {
    let id: String
    let name: String
    let goal: String
    let isNew: Bool

    static let samples = [
        Self(id: "mock-member", name: "Naser", goal: "Build a consistent meal routine", isNew: false),
        Self(id: "advisor-demo-mariam", name: "Mariam", goal: "Plan meals around training days", isNew: true),
    ]
}

struct AdvisorFeedback: Identifiable, Codable {
    var id = UUID()
    let clientID: String
    let date: Date
    let text: String
}

struct AdvisorPlanItem: Identifiable, Codable {
    var id = UUID()
    let day: Int
    let slot: NutritionMealSlot
    let serving: NutritionServing
}

struct AdvisorMealPlan: Identifiable, Codable {
    var id = UUID()
    var name = ""
    var items: [AdvisorPlanItem] = []
    var clientID: String?

    static let mealOrder: [NutritionMealSlot] = [.suhoor, .breakfast, .lunch, .dinner, .iftar, .snacks]

    var scheduledDays: [Int] { Set(items.map(\.day)).sorted() }

    func items(on day: Int, in slot: NutritionMealSlot) -> [AdvisorPlanItem] {
        items.filter { $0.day == day && $0.slot == slot }
    }
}

@Observable
final class AdvisorHubStore {
    private struct SavedData: Codable {
        var plans: [AdvisorMealPlan] = []
        var feedback: [AdvisorFeedback] = []
    }

    private let service: any HarakaSnapshotService
    private let key = "advisor.hub.v1"
    private var data: SavedData
    let clients = AdvisorClient.samples

    init(service: any HarakaSnapshotService) {
        self.service = service
        data = service.load(SavedData.self, key: key) ?? SavedData()
    }

    var plans: [AdvisorMealPlan] { data.plans }

    func plans(for clientID: String) -> [AdvisorMealPlan] {
        data.plans.filter { $0.clientID == clientID }
    }

    func feedback(for clientID: String) -> [AdvisorFeedback] {
        Array(data.feedback.filter { $0.clientID == clientID }.reversed())
    }

    func needsReview(_ client: AdvisorClient) -> Bool {
        !client.isNew && feedback(for: client.id).isEmpty
    }

    func diary(for client: AdvisorClient) -> NutritionStore {
        NutritionStore(memberID: client.id, service: service)
    }

    func sendFeedback(_ text: String, to client: AdvisorClient) {
        let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else { return }
        data.feedback.append(AdvisorFeedback(clientID: client.id, date: .now, text: message))
        persist()
    }

    func save(_ plan: AdvisorMealPlan) {
        if let index = data.plans.firstIndex(where: { $0.id == plan.id }) {
            data.plans[index] = plan
        } else {
            data.plans.insert(plan, at: 0)
        }
        persist()
    }

    func deletePlan(id: AdvisorMealPlan.ID) {
        data.plans.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        service.save(data, key: key)
    }
}
