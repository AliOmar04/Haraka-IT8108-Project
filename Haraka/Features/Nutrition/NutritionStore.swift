import Foundation
import Observation

struct NutritionValues: Codable, Equatable {
    var calories = 0.0
    var protein = 0.0
    var carbs = 0.0
    var fat = 0.0

    var isValidForCustomFood: Bool {
        [calories, protein, carbs, fat].allSatisfy { $0 >= 0 && ($0 * 20).isFinite }
    }

    func scaled(by servings: Double) -> Self {
        Self(calories: calories * servings, protein: protein * servings,
             carbs: carbs * servings, fat: fat * servings)
    }

    static func + (lhs: Self, rhs: Self) -> Self {
        Self(calories: lhs.calories + rhs.calories, protein: lhs.protein + rhs.protein,
             carbs: lhs.carbs + rhs.carbs, fat: lhs.fat + rhs.fat)
    }
}

struct NutritionFood: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    let portion: String
    let values: NutritionValues
    var imageLabels: [String] = []

    // Illustrative demo estimates per listed portion.
    static let catalog: [Self] = [
        .init(id: "machboos", name: "Chicken Machboos", portion: "1 plate",
              values: .init(calories: 520, protein: 32, carbs: 62, fat: 16),
              imageLabels: ["machboos", "kabsa"]),
        .init(id: "harees", name: "Harees", portion: "1 bowl",
              values: .init(calories: 310, protein: 19, carbs: 40, fat: 8), imageLabels: ["harees"]),
        .init(id: "balaleet", name: "Balaleet", portion: "1 bowl",
              values: .init(calories: 360, protein: 11, carbs: 54, fat: 12), imageLabels: ["balaleet"]),
        .init(id: "rice", name: "Cooked Rice", portion: "1 cup",
              values: .init(calories: 205, protein: 4, carbs: 45, fat: 0.5), imageLabels: ["rice"]),
        .init(id: "banana", name: "Banana", portion: "1 medium banana",
              values: .init(calories: 105, protein: 1.3, carbs: 27, fat: 0.4), imageLabels: ["banana"]),
        .init(id: "apple", name: "Apple", portion: "1 medium apple",
              values: .init(calories: 95, protein: 0.5, carbs: 25, fat: 0.3), imageLabels: ["apple"]),
        .init(id: "egg", name: "Boiled Egg", portion: "1 large egg",
              values: .init(calories: 78, protein: 6, carbs: 0.6, fat: 5), imageLabels: ["boiled egg"]),
        .init(id: "dates", name: "Dates", portion: "2 Medjool dates",
              values: .init(calories: 132, protein: 0.9, carbs: 36, fat: 0.1), imageLabels: ["date fruit"]),
        .init(id: "yogurt", name: "Plain Greek Yogurt", portion: "170 g",
              values: .init(calories: 100, protein: 17, carbs: 6, fat: 0), imageLabels: ["yogurt"]),
        .init(id: "demo-oats", name: "Rolled Oats", portion: "40 g",
              values: .init(calories: 150, protein: 5, carbs: 27, fat: 3)),
        .init(id: "chicken-breast", name: "Grilled Chicken Breast", portion: "100 g",
              values: .init(calories: 165, protein: 31, carbs: 0, fat: 3.6)),
        .init(id: "salmon", name: "Cooked Salmon", portion: "100 g",
              values: .init(calories: 206, protein: 22, carbs: 0, fat: 12)),
        .init(id: "tuna", name: "Tuna in Water", portion: "100 g, drained",
              values: .init(calories: 116, protein: 26, carbs: 0, fat: 1)),
        .init(id: "beef", name: "Cooked Lean Ground Beef", portion: "100 g",
              values: .init(calories: 217, protein: 26, carbs: 0, fat: 12)),
        .init(id: "tofu", name: "Firm Tofu", portion: "100 g",
              values: .init(calories: 144, protein: 17, carbs: 3, fat: 9)),
        .init(id: "lentils", name: "Cooked Lentils", portion: "1 cup",
              values: .init(calories: 230, protein: 18, carbs: 40, fat: 0.8)),
        .init(id: "chickpeas", name: "Cooked Chickpeas", portion: "1 cup",
              values: .init(calories: 269, protein: 15, carbs: 45, fat: 4.3)),
        .init(id: "hummus", name: "Hummus", portion: "2 tbsp",
              values: .init(calories: 70, protein: 2, carbs: 5, fat: 5)),
        .init(id: "falafel", name: "Falafel", portion: "3 pieces",
              values: .init(calories: 170, protein: 7, carbs: 16, fat: 9)),
        .init(id: "shawarma", name: "Chicken Shawarma Wrap", portion: "1 wrap",
              values: .init(calories: 430, protein: 29, carbs: 42, fat: 16)),
        .init(id: "biryani", name: "Chicken Biryani", portion: "1 plate",
              values: .init(calories: 540, protein: 28, carbs: 65, fat: 19)),
        .init(id: "thareed", name: "Chicken Thareed", portion: "1 bowl",
              values: .init(calories: 380, protein: 24, carbs: 44, fat: 12)),
        .init(id: "lentil-soup", name: "Lentil Soup", portion: "1 cup",
              values: .init(calories: 170, protein: 10, carbs: 26, fat: 3.5)),
        .init(id: "pita", name: "Whole Wheat Pita", portion: "1 medium pita",
              values: .init(calories: 165, protein: 6, carbs: 34, fat: 1)),
        .init(id: "toast", name: "Whole Wheat Toast", portion: "1 slice",
              values: .init(calories: 80, protein: 4, carbs: 14, fat: 1)),
        .init(id: "quinoa", name: "Cooked Quinoa", portion: "1 cup",
              values: .init(calories: 222, protein: 8, carbs: 39, fat: 3.6)),
        .init(id: "pasta", name: "Cooked Pasta", portion: "1 cup",
              values: .init(calories: 200, protein: 7, carbs: 42, fat: 1)),
        .init(id: "potato", name: "Baked Potato", portion: "1 medium potato",
              values: .init(calories: 160, protein: 4, carbs: 37, fat: 0.2)),
        .init(id: "broccoli", name: "Cooked Broccoli", portion: "1 cup",
              values: .init(calories: 55, protein: 4, carbs: 11, fat: 0.6)),
        .init(id: "cucumber", name: "Cucumber", portion: "1 cup, sliced",
              values: .init(calories: 16, protein: 0.7, carbs: 3.8, fat: 0.1)),
        .init(id: "carrot", name: "Carrot", portion: "1 medium carrot",
              values: .init(calories: 25, protein: 0.6, carbs: 6, fat: 0.1)),
        .init(id: "tomato", name: "Tomato", portion: "1 medium tomato",
              values: .init(calories: 22, protein: 1.1, carbs: 4.8, fat: 0.2)),
        .init(id: "orange", name: "Orange", portion: "1 medium orange",
              values: .init(calories: 62, protein: 1.2, carbs: 15, fat: 0.2)),
        .init(id: "strawberries", name: "Strawberries", portion: "1 cup",
              values: .init(calories: 49, protein: 1, carbs: 12, fat: 0.5)),
        .init(id: "mango", name: "Mango", portion: "1 cup, sliced",
              values: .init(calories: 99, protein: 1.4, carbs: 25, fat: 0.6)),
        .init(id: "avocado", name: "Avocado", portion: "100 g",
              values: .init(calories: 160, protein: 2, carbs: 8.5, fat: 15)),
        .init(id: "almonds", name: "Almonds", portion: "28 g",
              values: .init(calories: 164, protein: 6, carbs: 6, fat: 14)),
        .init(id: "peanut-butter", name: "Peanut Butter", portion: "1 tbsp",
              values: .init(calories: 95, protein: 4, carbs: 3.5, fat: 8)),
        .init(id: "milk", name: "Whole Milk", portion: "1 cup",
              values: .init(calories: 149, protein: 8, carbs: 12, fat: 8)),
        .init(id: "laban", name: "Plain Laban", portion: "1 cup",
              values: .init(calories: 110, protein: 7, carbs: 10, fat: 5)),
        .init(id: "labneh", name: "Plain Labneh", portion: "2 tbsp",
              values: .init(calories: 55, protein: 3, carbs: 2, fat: 4)),
        .init(id: "olive-oil", name: "Olive Oil", portion: "1 tbsp",
              values: .init(calories: 119, protein: 0, carbs: 0, fat: 13.5)),
        .init(id: "water", name: "Water", portion: "1 cup",
              values: .init(calories: 0, protein: 0, carbs: 0, fat: 0)),
        .init(id: "coffee", name: "Black Coffee", portion: "1 cup",
              values: .init(calories: 2, protein: 0.3, carbs: 0, fat: 0)),
    ]

    private static let customIDPrefix = "custom-"

    var isCustom: Bool { id.hasPrefix(Self.customIDPrefix) }

    static func custom(name: String, portion: String, values: NutritionValues) -> Self? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let portion = portion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !portion.isEmpty, values.isValidForCustomFood else { return nil }
        return Self(id: customIDPrefix + UUID().uuidString, name: name, portion: portion, values: values)
    }


}

enum NutritionMealSlot: String, CaseIterable, Codable, Identifiable {
    case breakfast, lunch, dinner, snacks, suhoor, iftar
    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .breakfast: "Breakfast"
        case .lunch: "Lunch"
        case .dinner: "Dinner"
        case .snacks: "Snacks"
        case .suhoor: "Suhoor"
        case .iftar: "Iftar"
        }
    }

    static func slots(ramadan: Bool) -> [Self] {
        ramadan ? [.suhoor, .iftar, .snacks] : [.breakfast, .lunch, .dinner, .snacks]
    }

    static func suggested(ramadan: Bool, now: Date = .now, calendar: Calendar = .current) -> Self {
        let hour = calendar.component(.hour, from: now)
        if ramadan { return hour < 6 ? .suhoor : .iftar }
        switch hour {
        case 5..<11: return .breakfast
        case 11..<16: return .lunch
        case 16..<22: return .dinner
        default: return .snacks
        }
    }
}

struct NutritionServing: Identifiable, Codable {
    var id = UUID()
    let food: NutritionFood
    var count = 1.0

    var values: NutritionValues { food.values.scaled(by: count) }
}

struct NutritionEntry: Identifiable, Codable {
    var id = UUID()
    let date: Date
    let slot: NutritionMealSlot
    let serving: NutritionServing
}

struct SavedNutritionMeal: Identifiable, Codable {
    var id = UUID()
    let name: String
    let servings: [NutritionServing]
}

@Observable
final class NutritionStore {
    private struct Diary: Codable {
        var entries: [NutritionEntry] = []
        var favorites: Set<String> = []
        var savedMeals: [SavedNutritionMeal] = []
        // Older diaries omit this field.
        var customFoods: [NutritionFood]?
        var ramadan = false
    }

    private var diary: Diary
    private let service: any HarakaSnapshotService
    private let key: String

    let targets = NutritionValues(calories: 2100, protein: 120, carbs: 250, fat: 70)

    init(memberID: String, service: any HarakaSnapshotService) {
        let key = "nutrition.diary.v1." + memberID
        self.key = key
        self.service = service
        diary = service.load(Diary.self, key: key) ?? Diary()
    }

    var ramadan: Bool {
        get { diary.ramadan }
        set { diary.ramadan = newValue; persist() }
    }

    var savedMeals: [SavedNutritionMeal] { diary.savedMeals }
    var searchableFoods: [NutritionFood] { (diary.customFoods ?? []) + NutritionFood.catalog }
    var favoriteFoods: [NutritionFood] {
        let knownFoods = searchableFoods
        let knownIDs = Set(knownFoods.map(\.id))
        return (knownFoods + recentFoods.filter { !knownIDs.contains($0.id) })
            .filter { isFavorite($0) }
    }

    var loggedDays: Set<Date> {
        Set(diary.entries.map { Calendar.current.startOfDay(for: $0.date) })
    }

    var recentFoods: [NutritionFood] {
        var seen = Set<String>()
        return diary.entries.reversed().compactMap { entry in
            let food = entry.serving.food
            return seen.insert(food.id).inserted ? food : nil
        }
    }

    func entries(on date: Date) -> [NutritionEntry] {
        diary.entries.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
    }

    func totals(on date: Date) -> NutritionValues {
        entries(on: date).reduce(NutritionValues()) { $0 + $1.serving.values }
    }

    func add(_ servings: [NutritionServing], on date: Date, to slot: NutritionMealSlot) {
        var customFoods = diary.customFoods ?? []
        var savedIDs = Set(customFoods.map(\.id))
        for serving in servings where serving.food.isCustom && savedIDs.insert(serving.food.id).inserted {
            customFoods.append(serving.food)
        }
        diary.customFoods = customFoods
        diary.entries.append(contentsOf: servings.map {
            NutritionEntry(date: date, slot: slot, serving: $0)
        })
        persist()
    }

    func remove(_ entry: NutritionEntry) {
        diary.entries.removeAll { $0.id == entry.id }
        persist()
    }

    func isFavorite(_ food: NutritionFood) -> Bool { diary.favorites.contains(food.id) }

    func toggleFavorite(_ food: NutritionFood) {
        if diary.favorites.remove(food.id) == nil { diary.favorites.insert(food.id) }
        persist()
    }

    func saveMeal(named name: String, entries: [NutritionEntry]) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !entries.isEmpty else { return }
        diary.savedMeals.append(SavedNutritionMeal(name: name, servings: entries.map(\.serving)))
        persist()
    }

    private func persist() {
        service.save(diary, key: key)
    }
}
