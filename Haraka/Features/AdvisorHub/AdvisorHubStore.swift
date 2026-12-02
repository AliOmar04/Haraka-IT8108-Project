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
}

@Observable
final class AdvisorHubStore {
    private struct SavedData: Codable {
        var plans: [AdvisorMealPlan] = []
        var feedback: [AdvisorFeedback] = []
    }

    private let defaults: UserDefaults?
    private let key = "advisor.hub.v1"
    private var data: SavedData
    let clients = AdvisorClient.samples

    init() {
        let defaults: UserDefaults? = FirebaseSetup.usesSampleData ? nil : .standard
        self.defaults = defaults
        data = defaults?.data(forKey: key)
            .flatMap { try? JSONDecoder().decode(SavedData.self, from: $0) } ?? SavedData()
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
        NutritionStore(memberID: client.id, defaults: defaults)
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

    private func persist() {
        if let defaults, let payload = try? JSONEncoder().encode(data) {
            defaults.set(payload, forKey: key)
        }
    }
}
