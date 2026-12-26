import FirebaseFirestore
import Foundation
import Testing
@testable import Haraka

@MainActor
struct NutritionStoreTests {
    private func loadedStore(_ service: MockNutritionService) async -> NutritionStore {
        let store = NutritionStore(service: service)
        await store.load()
        return store
    }

    @Test func totalsTrackServingsDateAndRemoval() async throws {
        let store = await loadedStore(MockNutritionService())
        let food = try #require(NutritionFood.catalog.first { $0.id == "machboos" })
        let today = Date.now
        let yesterday = try #require(Calendar.current.date(byAdding: .day, value: -1, to: today))
        try await store.add([NutritionServing(food: food, count: 1.5)], on: today, to: .lunch)
        try await store.add([NutritionServing(food: food)], on: yesterday, to: .dinner)

        let entry = try #require(store.entries(on: today).first)
        #expect(entry.slot == .lunch)
        #expect(store.totals(on: today) == NutritionValues(calories: 780, protein: 48, carbs: 93, fat: 24))
        #expect(store.totals(on: yesterday).calories == 520)
        try await store.remove(entry)
        #expect(store.totals(on: today) == NutritionValues())
    }

    @Test func diaryPreferencesFavoritesAndSavedMealsAreMemberScoped() async throws {
        var member = "member"
        let service = MockNutritionService(memberID: { member })
        let store = await loadedStore(service)
        let food = try #require(NutritionFood.catalog.first)
        let today = Date.now
        try await store.setRamadan(true)
        try await store.toggleFavorite(food)
        try await store.add([NutritionServing(food: food)], on: today, to: .iftar)
        try await store.saveMeal(named: " Dinner ", entries: store.entries(on: today))

        let reopened = await loadedStore(service)
        #expect(reopened.ramadan)
        #expect(reopened.favoriteFoods == [food])
        #expect(reopened.savedMeals.first?.name == "Dinner")
        #expect(reopened.entries(on: today).first?.slot == .iftar)

        member = "other"
        let other = await loadedStore(service)
        #expect(other.entries(on: today).isEmpty)
        #expect(other.favoriteFoods.isEmpty)
    }

    @Test func customFoodScalesAndRemainsSearchableAfterRemovingEntry() async throws {
        let service = MockNutritionService()
        let store = await loadedStore(service)
        let food = try #require(NutritionFood.custom(
            name: " Homemade Stew ", portion: " 1 bowl ",
            values: NutritionValues(calories: 300, protein: 20, carbs: 30, fat: 10)
        ))
        let today = Date.now
        try await store.add([NutritionServing(food: food, count: 1.5)], on: today, to: .dinner)
        #expect(store.totals(on: today) == NutritionValues(calories: 450, protein: 30, carbs: 45, fat: 15))
        try await store.toggleFavorite(food)
        try await store.remove(try #require(store.entries(on: today).first))

        let reopened = await loadedStore(service)
        #expect(reopened.searchableFoods.filter { $0.id == food.id }.count == 1)
        #expect(reopened.favoriteFoods.map(\.name) == ["Homemade Stew"])
        #expect(food.portion == "1 bowl")
    }

    @Test func customFoodRejectsMissingPortionsAndInvalidNutrition() {
        #expect(NutritionFood.custom(name: "Stew", portion: " ", values: .init()) == nil)
        #expect(NutritionFood.custom(name: "Stew", portion: "1 bowl", values: .init(protein: -1)) == nil)
        #expect(NutritionFood.custom(name: "Stew", portion: "1 bowl", values: .init(calories: .infinity)) == nil)
    }

    @Test func editingALoggedFoodChangesServingsAndMeal() async throws {
        let service = MockNutritionService()
        let store = await loadedStore(service)
        let food = try #require(NutritionFood.catalog.first { $0.id == "machboos" })
        try await store.add([NutritionServing(food: food)], on: .now, to: .lunch)

        var entry = try #require(store.entries.first)
        entry.serving.count = 2
        entry.slot = .dinner
        try await store.update(entry)

        for diary in [store, await loadedStore(service)] {
            #expect(diary.entries == [entry], "The food is changed, not added again")
            #expect(diary.totals(on: .now).calories == 1040)
        }
    }

    @Test func failedChangesLeaveTheDiaryAsItWasAndARetryLogsOnce() async throws {
        let service = MockNutritionService()
        let store = await loadedStore(service)
        let food = try #require(NutritionFood.catalog.first)
        let meal = [NutritionServing(food: food)]

        service.isOffline = true
        await #expect(throws: DeadlineError.self) { try await store.add(meal, on: .now, to: .lunch) }
        await #expect(throws: DeadlineError.self) { try await store.toggleFavorite(food) }
        #expect(store.entries.isEmpty)
        #expect(!store.isFavorite(food))

        service.isOffline = false
        try await store.add(meal, on: .now, to: .lunch)
        try await store.add(meal, on: .now, to: .lunch)
        #expect(store.entries.count == 1)
        #expect(await loadedStore(service).entries.count == 1)
    }

    @Test func nothingIsSavedOverADiaryThatDidNotLoad() async throws {
        let service = MockNutritionService()
        let food = try #require(NutritionFood.catalog.first)
        try await loadedStore(service).toggleFavorite(food)

        service.isOffline = true
        let store = await loadedStore(service)
        #expect(store.didFailToLoad)
        service.isOffline = false
        await #expect(throws: NutritionNotLoadedError.self) { try await store.setRamadan(true) }

        await store.load()
        #expect(store.isFavorite(food), "The favourite is still there")
    }

    @Test func olderDaysAreLoadedWhenOpened() async throws {
        let service = MockNutritionService()
        let food = try #require(NutritionFood.catalog.first)
        let old = try #require(Calendar.current.date(byAdding: .day, value: -90, to: .now))
        try await service.save([NutritionEntry(date: old, slot: .lunch, serving: NutritionServing(food: food))])

        let store = await loadedStore(service)
        #expect(!store.isLoaded(old))
        await store.load(showing: old)
        #expect(store.isLoaded(old))
        #expect(store.entries(on: old).count == 1)
    }

    // MARK: Targets

    @Test func ownTargetsAreSavedAndCheckedAndCanBeRemoved() async throws {
        let service = MockNutritionService()
        let store = await loadedStore(service)
        #expect(store.targets == NutritionTargets.standard)

        let own = NutritionValues(calories: 1800, protein: 100, carbs: 200, fat: 60)
        try await store.setTargets(own)
        try await store.setTargets(NutritionValues(calories: 300, protein: 100, carbs: 200, fat: 60))
        #expect(await loadedStore(service).targets == own, "300 kcal is refused")

        try await store.setTargets(nil)
        #expect(await loadedStore(service).targets == NutritionTargets.standard)
    }

    @Test func suggestedTargetsFollowTheHealthProfile() throws {
        var health = HealthProfile(age: 21, heightCm: 175, weightKg: 70, activityLevel: .moderate)
        let steady = try #require(NutritionTargets.suggested(for: health))
        // 10 × 70 + 6.25 × 175 − 5 × 21 − 78 = 1610.75, × 1.55 = 2496.7
        #expect(steady.calories == 2500)
        #expect(NutritionTargets.isValid(steady))
        let fromMacros = steady.protein * 4 + steady.carbs * 4 + steady.fat * 9
        #expect(abs(fromMacros - steady.calories) < 10, "The macros add up to the calories")

        health.goals = [.loseWeight]
        #expect(try #require(NutritionTargets.suggested(for: health)).calories == 2100)

        health.age = 16
        #expect(NutritionTargets.suggested(for: health) == nil, "The formula is for adults")
        #expect(NutritionTargets.suggested(for: HealthProfile()) == nil)
    }

    // MARK: Firestore documents

    /// What is written to Firestore reads back the same. No internet needed.
    @Test func documentsSurviveFirestoreEncoding() throws {
        let food = try #require(NutritionFood.custom(name: "Stew", portion: "1 bowl", values: .init(calories: 300)))
        let serving = NutritionServing(food: food, count: 1.25)
        let entry = NutritionEntry(date: Date(timeIntervalSince1970: 1_790_000_000), slot: .iftar, serving: serving)
        let profile = NutritionProfile(
            favorites: ["rice", "egg"], savedMeals: [SavedNutritionMeal(name: "Iftar", servings: [serving])],
            customFoods: [food], ramadan: true, targets: NutritionValues(calories: 1800, protein: 100, carbs: 200, fat: 60)
        )
        let encoder = Firestore.Encoder(), decoder = Firestore.Decoder()
        #expect(try decoder.decode(NutritionEntry.self, from: encoder.encode(entry)) == entry)
        #expect(try decoder.decode(NutritionProfile.self, from: encoder.encode(profile)) == profile)
        #expect(try encoder.encode(entry)["date"] is Timestamp, "The diary is searched by date")
    }
}
