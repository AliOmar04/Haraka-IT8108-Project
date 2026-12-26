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

struct NutritionServing: Identifiable, Codable, Equatable {
    var id = UUID()
    let food: NutritionFood
    var count = 1.0

    /// How many servings can be logged, in steps of a quarter.
    static let countRange = 0.25...20.0
    static let countStep = 0.25

    var values: NutritionValues { food.values.scaled(by: count) }
}

struct NutritionEntry: Identifiable, Codable, Equatable {
    var id = UUID()
    let date: Date
    var slot: NutritionMealSlot
    var serving: NutritionServing
}

struct SavedNutritionMeal: Identifiable, Codable, Equatable {
    var id = UUID()
    let name: String
    let servings: [NutritionServing]
}

/// What a member's diary keeps besides the logged foods.
struct NutritionProfile: Codable, Equatable {
    var favorites: Set<String> = []
    var savedMeals: [SavedNutritionMeal] = []
    var customFoods: [NutritionFood] = []
    var ramadan = false
    /// The member's own daily targets, or `nil` to use `NutritionTargets.standard`.
    var targets: NutritionValues?

    var dailyTargets: NutritionValues { targets ?? NutritionTargets.standard }
}

/// Daily calorie and macro targets (Feature 7).
enum NutritionTargets {
    static let standard = NutritionValues(calories: 2100, protein: 120, carbs: 250, fat: 70)

    /// Limits that keep out typing mistakes and very low targets. They are not medical advice.
    static let calorieRange = 1200.0...6000.0
    static let macroRange = 1.0...1000.0

    static func isValid(_ targets: NutritionValues) -> Bool {
        calorieRange.contains(targets.calories)
            && [targets.protein, targets.carbs, targets.fat].allSatisfy(macroRange.contains)
    }

    /// An estimate from the member's health profile, or `nil` when age, height or weight is missing.
    /// Also `nil` under 18, because this formula is for adults.
    ///
    /// Resting calories come from the Mifflin-St Jeor formula. It adds 5 for men and takes away 161 for
    /// women; the profile doesn't ask, so this uses the middle (-78). That is multiplied by how active
    /// the member is, then lowered to lose weight or raised to build muscle.
    static func suggested(for health: HealthProfile) -> NutritionValues? {
        guard let age = health.age, let height = health.heightCm, let weight = health.weightKg, age >= 18 else { return nil }

        let resting = 10 * weight + 6.25 * Double(height) - 5 * Double(age) - 78
        let activity = switch health.activityLevel {
        case .low: 1.2
        case .moderate: 1.55
        case .high: 1.725
        }
        var calories = resting * activity
        if health.goals.contains(.loseWeight) { calories -= 400 }
        if health.goals.contains(.buildMuscle) { calories += 250 }
        calories = min(max((calories / 10).rounded() * 10, calorieRange.lowerBound), calorieRange.upperBound)

        // Protein by body weight (at most 30% of the calories), 30% from fat and the rest from carbs.
        // A gram of protein or carbs has 4 kcal, a gram of fat has 9.
        let needsMoreProtein = !health.goals.isDisjoint(with: [.loseWeight, .buildMuscle])
        let protein = min(weight * (needsMoreProtein ? 1.6 : 1.2), calories * 0.3 / 4).rounded()
        let fat = (calories * 0.3 / 9).rounded()
        let carbs = ((calories - protein * 4 - fat * 9) / 4).rounded()
        return NutritionValues(calories: calories, protein: protein, carbs: carbs, fat: fat)
    }
}

/// A saved change was refused because the diary hasn't been loaded: saving now could overwrite what is
/// in the database.
struct NutritionNotLoadedError: Error {}

/// The signed-in member's nutrition diary (Feature 7). Created in `HarakaApp` and injected with
/// `.environment(_:)`. If a change can't be saved, the method throws and
/// the diary stays as it was.
@Observable
final class NutritionStore {
    private(set) var profile = NutritionProfile()
    /// Logged foods from `loadedFrom` until now, oldest first.
    private(set) var entries: [NutritionEntry] = []
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false

    @ObservationIgnored private let service: any NutritionService
    @ObservationIgnored private let calendar = Calendar.current
    /// The first day that has been loaded. Older days are loaded when the member opens them.
    private var loadedFrom = Date.distantFuture

    /// Recent foods come from these days.
    private static let recentDays = 30

    init(service: any NutritionService = MockNutritionService()) {
        self.service = service
    }

    /// Loads the diary up to `date` or the last 30 days, whichever goes back further. Safe to call
    /// again, e.g. to retry after a failure.
    func load(showing date: Date = .now) async {
        do {
            let recent = calendar.date(byAdding: .day, value: -Self.recentDays, to: .now) ?? .now
            let start = calendar.startOfDay(for: min(recent, date, loadedFrom))
            let member = service.memberID
            let loadedProfile = try await service.profile(of: member)
            entries = try await service.entries(of: member, from: start, to: .distantFuture)
            profile = loadedProfile
            loadedFrom = start
            didFailToLoad = false
        } catch {
            didFailToLoad = true
        }
        hasLoaded = true
    }

    /// Whether `date` is ready to show.
    func isLoaded(_ date: Date) -> Bool { date >= loadedFrom }

    var targets: NutritionValues { profile.dailyTargets }
    var ramadan: Bool { profile.ramadan }
    var savedMeals: [SavedNutritionMeal] { profile.savedMeals }
    var searchableFoods: [NutritionFood] { profile.customFoods + NutritionFood.catalog }
    var favoriteFoods: [NutritionFood] { searchableFoods.filter(isFavorite) }

    var recentFoods: [NutritionFood] {
        var seen = Set<String>()
        return entries.reversed().compactMap { entry in
            let food = entry.serving.food
            return seen.insert(food.id).inserted ? food : nil
        }
    }

    func entries(on date: Date) -> [NutritionEntry] {
        entries.filter { calendar.isDate($0.date, inSameDayAs: date) }
    }

    func totals(on date: Date) -> NutritionValues {
        entries(on: date).reduce(NutritionValues()) { $0 + $1.serving.values }
    }

    // MARK: Logged foods

    /// Logs a meal. Each entry reuses the serving's id, so logging the same meal again after a failure
    /// can't add it twice.
    func add(_ servings: [NutritionServing], on date: Date, to slot: NutritionMealSlot) async throws {
        try checkLoaded()
        let knownIDs = Set(profile.customFoods.map(\.id))
        var newFoods: [NutritionFood] = []
        for food in servings.map(\.food) where food.isCustom && !knownIDs.contains(food.id) && !newFoods.contains(food) {
            newFoods.append(food)
        }
        if !newFoods.isEmpty {
            try await changeProfile { $0.customFoods += newFoods }
        }

        let new = servings.map { NutritionEntry(id: $0.id, date: date, slot: slot, serving: $0) }
        try await service.save(new)
        let ids = Set(new.map(\.id))
        entries.removeAll { ids.contains($0.id) }
        entries = (entries + new).sorted { $0.date < $1.date }
    }

    /// Saves a change to a food that is already logged: its servings or its meal.
    func update(_ entry: NutritionEntry) async throws {
        try await service.save([entry])
        if let index = entries.firstIndex(where: { $0.id == entry.id }) {
            entries[index] = entry
        }
    }

    func remove(_ entry: NutritionEntry) async throws {
        try await service.delete(entry.id)
        entries.removeAll { $0.id == entry.id }
    }

    // MARK: Favourites, saved meals and targets

    func isFavorite(_ food: NutritionFood) -> Bool { profile.favorites.contains(food.id) }

    func toggleFavorite(_ food: NutritionFood) async throws {
        try await changeProfile { profile in
            if profile.favorites.remove(food.id) == nil { profile.favorites.insert(food.id) }
        }
    }

    func setRamadan(_ isOn: Bool) async throws {
        try await changeProfile { $0.ramadan = isOn }
    }

    func saveMeal(named name: String, entries: [NutritionEntry]) async throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !entries.isEmpty else { return }
        try await changeProfile { $0.savedMeals.append(SavedNutritionMeal(name: name, servings: entries.map(\.serving))) }
    }

    /// Saves the member's own targets, or goes back to the standard ones with `nil`.
    func setTargets(_ targets: NutritionValues?) async throws {
        if let targets, !NutritionTargets.isValid(targets) { return }
        try await changeProfile { $0.targets = targets }
    }

    /// Shows the change at once and saves it. If saving fails the old value comes back.
    private func changeProfile(_ change: (inout NutritionProfile) -> Void) async throws {
        try checkLoaded()
        let previous = profile
        change(&profile)
        let changed = profile
        do {
            try await service.save(changed)
        } catch {
            // Only when nothing newer was changed in the meantime.
            if profile == changed { profile = previous }
            throw error
        }
    }

    private func checkLoaded() throws {
        guard loadedFrom != .distantFuture else { throw NutritionNotLoadedError() }
    }
}
