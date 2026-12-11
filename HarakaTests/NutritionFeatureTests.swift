import Foundation
import Testing
@testable import Haraka

@MainActor
struct NutritionStoreTests {
    @Test func totalsTrackServingsDateAndRemoval() throws {
        let store = NutritionStore(memberID: "member", service: MockSnapshotService())
        let food = try #require(NutritionFood.catalog.first { $0.id == "machboos" })
        let today = Date.now
        let yesterday = try #require(Calendar.current.date(byAdding: .day, value: -1, to: today))
        store.add([NutritionServing(food: food, count: 1.5)], on: today, to: .lunch)
        store.add([NutritionServing(food: food)], on: yesterday, to: .dinner)

        let entry = try #require(store.entries(on: today).first)
        #expect(entry.slot == .lunch)
        #expect(store.totals(on: today) == NutritionValues(calories: 780, protein: 48, carbs: 93, fat: 24))
        #expect(store.totals(on: yesterday).calories == 520)
        store.remove(entry)
        #expect(store.totals(on: today) == NutritionValues())
    }

    @Test func diaryPreferencesFavoritesAndSavedMealsAreMemberScoped() throws {
        let service = MockSnapshotService()
        let store = NutritionStore(memberID: "member", service: service)
        let food = try #require(NutritionFood.catalog.first)
        let today = Date.now
        store.ramadan = true
        store.toggleFavorite(food)
        store.add([NutritionServing(food: food)], on: today, to: .iftar)
        store.saveMeal(named: " Dinner ", entries: store.entries(on: today))

        let reopened = NutritionStore(memberID: "member", service: service)
        #expect(reopened.ramadan)
        #expect(reopened.favoriteFoods == [food])
        #expect(reopened.savedMeals.first?.name == "Dinner")
        #expect(reopened.entries(on: today).first?.slot == .iftar)
        #expect(NutritionStore(memberID: "other", service: service).entries(on: today).isEmpty)
    }

    @Test func customFoodScalesAndRemainsSearchableAfterRemovingEntry() throws {
        let service = MockSnapshotService()
        let store = NutritionStore(memberID: "member", service: service)
        let food = try #require(NutritionFood.custom(
            name: " Homemade Stew ", portion: " 1 bowl ",
            values: NutritionValues(calories: 300, protein: 20, carbs: 30, fat: 10)
        ))
        let today = Date.now
        store.add([NutritionServing(food: food, count: 1.5)], on: today, to: .dinner)
        #expect(store.totals(on: today) == NutritionValues(calories: 450, protein: 30, carbs: 45, fat: 15))
        store.toggleFavorite(food)
        store.remove(try #require(store.entries(on: today).first))

        let reopened = NutritionStore(memberID: "member", service: service)
        #expect(reopened.searchableFoods.filter { $0.id == food.id }.count == 1)
        #expect(reopened.favoriteFoods.map(\.name) == ["Homemade Stew"])
        #expect(food.portion == "1 bowl")
        #expect(!NutritionStore(memberID: "other", service: service).searchableFoods.contains(food))
    }

    @Test func customFoodRejectsMissingPortionsAndInvalidNutrition() {
        #expect(NutritionFood.custom(name: "Stew", portion: " ", values: .init()) == nil)
        #expect(NutritionFood.custom(name: "Stew", portion: "1 bowl", values: .init(protein: -1)) == nil)
        #expect(NutritionFood.custom(name: "Stew", portion: "1 bowl", values: .init(calories: .infinity)) == nil)
    }

    @Test func oldDiaryWithoutCustomFoodsStillLoads() throws {
        struct PreviousDiary: Encodable {
            let entries: [NutritionEntry]
            let favorites: Set<String> = []
            let savedMeals: [SavedNutritionMeal] = []
            let ramadan = false
        }
        let service = MockSnapshotService()
        let food = try #require(NutritionFood.catalog.first { $0.id == "machboos" })
        let date = Date.now
        let entry = NutritionEntry(date: date, slot: .lunch, serving: NutritionServing(food: food))
        service.save(PreviousDiary(entries: [entry]), key: "nutrition.diary.v1.member")
        let store = NutritionStore(memberID: "member", service: service)
        #expect(store.entries(on: date).first?.id == entry.id)
        #expect(store.searchableFoods.count == NutritionFood.catalog.count)
    }
}
