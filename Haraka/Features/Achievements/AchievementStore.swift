import Foundation
import Observation

enum AchievementBadge: String, CaseIterable, Codable, Identifiable {
    case firstMeal, mealRoutine, firstWorkout, personalBest

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .firstMeal: "First Meal"
        case .mealRoutine: "Meal Routine"
        case .firstWorkout: "First Workout"
        case .personalBest: "Personal Best"
        }
    }

    var requirement: LocalizedStringResource {
        switch self {
        case .firstMeal: "Log your first meal."
        case .mealRoutine: "Log meals on three different days."
        case .firstWorkout: "Save your first workout."
        case .personalBest: "Set a personal workout record."
        }
    }

    var symbol: String {
        switch self {
        case .firstMeal: "fork.knife"
        case .mealRoutine: "calendar"
        case .firstWorkout: "figure.strengthtraining.traditional"
        case .personalBest: "trophy.fill"
        }
    }

    var target: Int { self == .mealRoutine ? 3 : 1 }
    var reward: Int { self == .mealRoutine || self == .personalBest ? 50 : 25 }
}

@Observable
final class AchievementStore {
    private struct Ledger: Codable {
        var displayName: String?
        var nutritionDays: Set<Date> = []
        var workoutDays: Set<Date> = []
        var workoutIDs: Set<UUID> = []
        var hasPersonalRecord = false
        var earned: Set<AchievementBadge> = []
    }

    private let defaults: UserDefaults?
    private let key: String
    private var ledger: Ledger
    private(set) var pending: [AchievementBadge] = []

    init(memberID: String, defaults: UserDefaults?) {
        self.defaults = defaults
        key = "achievements.v1." + memberID
        ledger = defaults?.data(forKey: key)
            .flatMap { try? JSONDecoder().decode(Ledger.self, from: $0) } ?? Ledger()
    }

    var displayName: String? { ledger.displayName }
    var workoutCount: Int { ledger.workoutIDs.count }
    var earned: Set<AchievementBadge> { ledger.earned }
    var xp: Int { ledger.nutritionDays.count * 10 + workoutCount * 25 + earned.reduce(0) { $0 + $1.reward } }
    var level: Int { xp / 100 + 1 }

    var streak: Int {
        let calendar = Calendar.current
        let days = ledger.nutritionDays.union(ledger.workoutDays)
        var date = calendar.startOfDay(for: .now)
        if !days.contains(date) {
            date = calendar.date(byAdding: .day, value: -1, to: date) ?? date
        }
        var count = 0
        while days.contains(date) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: date) else { break }
            date = previous
        }
        return count
    }

    func progress(for badge: AchievementBadge) -> Int {
        switch badge {
        case .firstMeal, .mealRoutine: return min(badge.target, ledger.nutritionDays.count)
        case .firstWorkout: return min(badge.target, workoutCount)
        case .personalBest: return ledger.hasPersonalRecord ? 1 : 0
        }
    }

    func record(nutritionDays: Set<Date>, workout: CompletedWorkout?) {
        ledger.nutritionDays.formUnion(nutritionDays)
        if let workout {
            ledger.workoutIDs.insert(workout.id)
            ledger.workoutDays.insert(Calendar.current.startOfDay(for: workout.startedAt))
            ledger.hasPersonalRecord = ledger.hasPersonalRecord || !workout.personalRecords.isEmpty
        }

        for badge in AchievementBadge.allCases where progress(for: badge) >= badge.target {
            if ledger.earned.insert(badge).inserted { pending.append(badge) }
        }
        persist()
    }

    func acknowledge(_ badge: AchievementBadge) { pending.removeAll { $0 == badge } }

    func rename(_ name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        ledger.displayName = name
        persist()
    }

    private func persist() {
        if let defaults, let payload = try? JSONEncoder().encode(ledger) {
            defaults.set(payload, forKey: key)
        }
    }
}
