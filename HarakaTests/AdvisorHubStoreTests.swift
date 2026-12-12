import Foundation
import Testing
@testable import Haraka

@MainActor
struct AdvisorHubStoreTests {
    @Test func advisorReadsMemberDiaryAndFeedbackSurvivesReload() throws {
        let service = MockSnapshotService()
        let store = AdvisorHubStore(service: service)
        let client = try #require(store.clients.first)
        let diary = NutritionStore(memberID: client.id, service: service)
        let food = try #require(NutritionFood.catalog.first)
        let today = Date.now
        diary.add([NutritionServing(food: food)], on: today, to: .lunch)
        #expect(store.diary(for: client).totals(on: today) == food.values)
        #expect(store.needsReview(client))
        store.sendFeedback("  ", to: client)
        #expect(store.feedback(for: client.id).isEmpty)
        store.sendFeedback(" Add fruit ", to: client)
        let reopened = AdvisorHubStore(service: service)
        #expect(reopened.feedback(for: client.id).first?.text == "Add fruit")
        #expect(!reopened.needsReview(client))
        #expect(reopened.feedback(for: "other").isEmpty)
    }

    @Test func savingAnAssignmentUpdatesExistingDraft() throws {
        let service = MockSnapshotService()
        let store = AdvisorHubStore(service: service)
        let client = try #require(store.clients.first)
        var plan = AdvisorMealPlan(name: "Training Day")
        store.save(plan)
        #expect(store.plans(for: client.id).isEmpty)
        plan.clientID = client.id
        store.save(plan)
        let reopened = AdvisorHubStore(service: service)
        #expect(reopened.plans.count == 1)
        #expect(reopened.plans(for: client.id).first?.id == plan.id)
    }
}
