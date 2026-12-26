import FirebaseFirestore
import Foundation
import Testing
@testable import Haraka

@MainActor
struct AdvisorHubStoreTests {
    /// The same in-memory services for the member and the advisor, like one app run with `-sampleData`.
    @MainActor private final class Demo {
        /// Who is signed in. The services keep it, because they can outlive the demo.
        private final class Session { var userID = "mock-advisor" }

        private let session = Session()
        let advisors: MockAdvisorService
        let nutrition: MockNutritionService

        init() {
            let session = session
            advisors = MockAdvisorService(userID: { session.userID })
            nutrition = MockNutritionService(memberID: { session.userID })
        }

        var userID: String {
            get { session.userID }
            set { session.userID = newValue }
        }

        func advisorHub() async -> AdvisorHubStore {
            userID = "mock-advisor"
            let store = AdvisorHubStore(service: advisors, nutrition: nutrition)
            await store.load()
            return store
        }

        func member() async -> MemberAdvisorStore {
            userID = "mock-member"
            let store = MemberAdvisorStore(service: advisors)
            await store.load()
            return store
        }
    }

    private func item(_ day: Int = 0) -> AdvisorPlanItem {
        AdvisorPlanItem(day: day, slot: .lunch, serving: NutritionServing(food: NutritionFood.catalog[0]))
    }

    @Test func advisorReadsMemberDiaryAndFeedbackReachesTheMember() async throws {
        let demo = Demo()
        demo.userID = "mock-member"
        let diary = NutritionStore(service: demo.nutrition)
        await diary.load()
        let food = try #require(NutritionFood.catalog.first)
        try await diary.add([NutritionServing(food: food)], on: .now, to: .lunch)
        let targets = NutritionValues(calories: 1800, protein: 100, carbs: 200, fat: 60)
        try await diary.setTargets(targets)

        let store = await demo.advisorHub()
        let client = try #require(store.clients.first { $0.id == "mock-member" })
        let week = try await store.diary(for: client)
        #expect(week.calories(on: .now) == food.values.calories)
        #expect(week.targets == targets, "The advisor sees the member's own targets")

        #expect(store.needsReview(client))
        try await store.sendFeedback("  ", to: client)
        #expect(store.feedback(for: client.id).isEmpty)
        try await store.sendFeedback(" Add fruit ", to: client)

        let reopened = await demo.advisorHub()
        #expect(reopened.feedback(for: client.id).first?.text == "Add fruit")
        #expect(!reopened.needsReview(client))
        #expect(reopened.feedback(for: "other").isEmpty)
        #expect(await demo.member().updates.feedback.map(\.text) == ["Add fruit"])
    }

    @Test func aClientNeedsReviewAgainAfterAWeek() async throws {
        let store = await Demo().advisorHub()
        let client = try #require(store.clients.first { $0.id == "mock-member" })
        try await store.sendFeedback("Good progress", to: client)
        #expect(!store.needsReview(client))
        #expect(store.needsReview(client, at: .now.addingTimeInterval(8 * 24 * 60 * 60)))
    }

    @Test func savingAnAssignmentUpdatesExistingDraft() async throws {
        let demo = Demo()
        let store = await demo.advisorHub()
        var plan = AdvisorMealPlan(name: "Training Day", items: [item()])
        try await store.save(plan)
        #expect(await demo.member().updates.plans.isEmpty, "A draft is not sent to anyone")

        plan.clientID = "mock-member"
        demo.userID = "mock-advisor"
        try await store.save(plan)
        #expect(await demo.advisorHub().plans.count == 1)
        #expect(await demo.member().updates.plans.map(\.id) == [plan.id])
    }

    @Test func assignmentsMoveBetweenClientsAndDeletionPersists() async throws {
        let demo = Demo()
        let store = await demo.advisorHub()
        var plan = AdvisorMealPlan(name: "Training Day", clientID: "mock-member")
        try await store.save(plan)
        #expect(store.client(of: plan)?.name == "Naser")

        plan.clientID = "advisor-demo-mariam"
        try await store.save(plan)
        #expect(await demo.member().updates.plans.isEmpty)

        plan.clientID = nil
        demo.userID = "mock-advisor"
        try await store.save(plan)
        let reopened = await demo.advisorHub()
        #expect(reopened.plans.map(\.id) == [plan.id])
        #expect(reopened.client(of: try #require(reopened.plans.first)) == nil)

        try await reopened.deletePlan(id: plan.id)
        #expect(await demo.advisorHub().plans.isEmpty)
    }

    @Test func aDuplicateIsANewDraftWithTheSameFoods() async throws {
        let demo = Demo()
        let store = await demo.advisorHub()
        let plan = AdvisorMealPlan(name: "Training Day", items: [item(), item(2)], weeks: 4, clientID: "mock-member")
        try await store.save(plan)
        try await store.save(plan.duplicate())

        let copy = try #require(await demo.advisorHub().plans.first { $0.id != plan.id })
        #expect(copy.name == "Training Day (Copy)")
        #expect(copy.items == plan.items)
        #expect(copy.weeks == 4)
        #expect(copy.clientID == nil, "The copy isn't assigned")
        #expect(await demo.member().updates.plans.map(\.id) == [plan.id])
    }

    @Test func durationGivesTheEndDateAndTheCurrentWeek() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 28)))
        let plan = AdvisorMealPlan(name: "Plan", weeks: 2, startDate: start)
        func day(_ offset: Int) throws -> Date { try #require(calendar.date(byAdding: .day, value: offset, to: start)) }

        #expect(calendar.isDate(plan.endDate, inSameDayAs: try day(13)))
        #expect(plan.progress(on: try day(-1), calendar: calendar) == .upcoming)
        #expect(plan.progress(on: start, calendar: calendar) == .week(1))
        #expect(plan.progress(on: try day(7), calendar: calendar) == .week(2))
        #expect(plan.progress(on: try day(13), calendar: calendar) == .week(2))
        #expect(plan.progress(on: try day(14), calendar: calendar) == .finished)
    }

    // MARK: Choosing an advisor

    @Test func leavingAnAdvisorRemovesTheClientAndHidesTheirUpdates() async throws {
        let demo = Demo()
        try await demo.advisorHub().save(AdvisorMealPlan(name: "Plan", items: [item()], clientID: "mock-member"))

        let member = await demo.member()
        #expect(member.advisor?.id == "mock-advisor")
        try await member.leaveAdvisor()
        #expect(member.advisor == nil)
        #expect(member.updates == AdvisorUpdates())
        #expect(!(await demo.advisorHub().clients.contains { $0.id == "mock-member" }))
    }

    @Test func choosingAnotherAdvisorMovesTheMember() async throws {
        let demo = Demo()
        let member = await demo.member()
        try await member.loadAdvisors()
        let yousef = try #require(member.advisors.first { $0.id == "sample-advisor-yousef" })
        try await member.choose(yousef)

        #expect(await demo.member().advisor == yousef)
        #expect(!(await demo.advisorHub().clients.contains { $0.id == "mock-member" }))
        demo.userID = yousef.id
        #expect(try await demo.advisors.clients().map(\.id) == ["mock-member"])
    }

    @Test func failuresAreReportedAndNothingChanges() async throws {
        let demo = Demo()
        let store = await demo.advisorHub()
        demo.advisors.isOffline = true
        await #expect(throws: DeadlineError.self) { try await store.save(AdvisorMealPlan(name: "Plan")) }
        #expect(store.plans.isEmpty)
        await store.load()
        #expect(store.didFailToLoad)
        #expect(store.clients.count == 2, "What was loaded before stays")
    }

    // MARK: Firestore documents

    @Test func plansAndFeedbackSurviveFirestoreEncoding() throws {
        let date = Date(timeIntervalSince1970: 1_790_000_000)
        var plan = AdvisorMealPlan(
            name: "Plan", items: [item()], weeks: 3, startDate: date, clientID: "a", advisorID: "b", createdAt: date
        )
        let encoder = Firestore.Encoder(), decoder = Firestore.Decoder()
        #expect(try decoder.decode(AdvisorMealPlan.self, from: encoder.encode(plan)) == plan)

        plan.clientID = nil
        #expect(try encoder.encode(plan)["clientID"] == nil, "An unassigned plan has no client in the database")

        let note = AdvisorFeedback(clientID: "a", advisorID: "b", date: date, text: "Add fruit")
        #expect(try decoder.decode(AdvisorFeedback.self, from: encoder.encode(note)) == note)
    }

    @Test func clientsAreReadFromTheirAccount() {
        let link: [String: Any] = ["advisorID": "b", "memberName": "Old name"]
        let client = FirestoreAdvisorService.client(id: "a", link: link, user: [
            "name": "Naser", "healthProfile": ["goals": ["buildMuscle", "unknown"]],
            "privacy": ["sharesProgressWithExperts": false],
        ])
        #expect(client.name == "Naser")
        #expect(client.goals == [.buildMuscle])
        #expect(!client.sharesMeals, "Privacy is respected")

        let withoutAccount = FirestoreAdvisorService.client(id: "a", link: link, user: [:])
        #expect(withoutAccount.name == "Old name")
        #expect(withoutAccount.sharesMeals)
    }
}
