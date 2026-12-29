import Foundation

/// The Wellness Score calculations. Each pillar is scored from 0 to 100 against the member's
/// targets, and the Wellness Score is the average of the four (25% each), so the number is fair
/// and easy to explain (Design Document, Tutor Interview question 5).
///
/// - Move: steps and active minutes, half each.
/// - Eat: calories close to the target, protein, and water, a third each.
/// - Rest: sleep against the target.
/// - Mind: the mood check-in and mindful minutes, half each (mindful minutes only until the
///   member checks in).
enum WellnessMath {

    /// `value / target`, kept between 0 and 1.
    static func share(_ value: Int, of target: Int) -> Double {
        guard target > 0 else { return 0 }
        return min(max(Double(value) / Double(target), 0), 1)
    }

    /// A share from 0 to 1 as a whole score from 0 to 100.
    static func points(_ share: Double) -> Int {
        Int((min(max(share, 0), 1) * 100).rounded())
    }

    static func scores(for day: WellnessDay, targets: WellnessTargets = .standard) -> PillarScores {
        PillarScores(
            move: points(moveShare(day, targets)),
            eat: points(eatShare(day, targets)),
            rest: points(share(day.sleepMinutes, of: targets.sleepMinutes)),
            mind: points(mindShare(day, targets))
        )
    }

    private static func moveShare(_ day: WellnessDay, _ targets: WellnessTargets) -> Double {
        (share(day.steps, of: targets.steps) + share(day.activeMinutes, of: targets.activeMinutes)) / 2
    }

    private static func eatShare(_ day: WellnessDay, _ targets: WellnessTargets) -> Double {
        // Eating nothing isn't "close to the target", so calories only count once something is logged.
        let calories = day.caloriesEaten > 0 ? calorieCloseness(day.caloriesEaten, target: targets.calories) : 0
        let protein = share(day.proteinGrams, of: targets.proteinGrams)
        let water = share(day.waterGlasses, of: targets.waterGlasses)
        return (calories + protein + water) / 3
    }

    /// 1 on the target, falling to 0 at twice the target (or at zero).
    static func calorieCloseness(_ eaten: Int, target: Int) -> Double {
        guard target > 0 else { return 0 }
        return max(0, 1 - abs(Double(eaten - target)) / Double(target))
    }

    private static func mindShare(_ day: WellnessDay, _ targets: WellnessTargets) -> Double {
        let mindful = share(day.mindfulMinutes, of: targets.mindfulMinutes)
        guard let mood = day.mood else { return mindful }
        return (mood.share + mindful) / 2
    }

    /// Adds the member's saved workouts from the same day (Feature 4) to the day's active minutes
    /// and calories burned, so finishing a workout raises the Move score straight away.
    static func including(
        _ workouts: [CompletedWorkout], in day: WellnessDay, calendar: Calendar = .current
    ) -> WellnessDay {
        let done = workouts.filter { calendar.isDate($0.startedAt, inSameDayAs: day.date) }
        var day = day
        day.activeMinutes += done.reduce(0) { $0 + Int($1.duration) / 60 }
        day.caloriesBurned += done.reduce(0) { $0 + $1.calories }
        return day
    }

    /// Adds the calories and protein of the foods in the member's Nutrition Diary (Feature 7) from the
    /// same day, so logging a meal changes the Eat score straight away.
    ///
    /// They are added when the score is shown, never saved in the `WellnessDay`. The diary stays the only
    /// place a meal is stored, so editing or deleting a food can't leave old calories behind.
    static func including(
        meals: [NutritionEntry], in day: WellnessDay, calendar: Calendar = .current
    ) -> WellnessDay {
        let eaten = meals
            .filter { calendar.isDate($0.date, inSameDayAs: day.date) }
            .reduce(NutritionValues()) { $0 + $1.serving.values }
        var day = day
        // Rounded after adding up, so small foods aren't lost one by one.
        day.caloriesEaten += Int(eaten.calories.rounded())
        day.proteinGrams += Int(eaten.protein.rounded())
        return day
    }

    /// One suggestion for the weakest pillar: what to do and roughly how many points it is worth.
    static func tip(for day: WellnessDay, targets: WellnessTargets = .standard) -> WellnessTip {
        let scores = scores(for: day, targets: targets)
        guard scores[scores.weakest] < 90 else {
            return WellnessTip(pillar: scores.weakest, message: "Great balance today. Keep it up!")
        }

        switch scores.weakest {
        case .rest:
            // At most half an hour: a realistic change for one night.
            let minutes = min(max(targets.sleepMinutes - day.sleepMinutes, 0), 30)
            let gain = points(Double(minutes) / Double(max(targets.sleepMinutes, 1)))
            return WellnessTip(
                pillar: .rest,
                message: "Going to bed \(minutes) minutes earlier could raise your Rest score by about \(gain) points."
            )
        case .move:
            // Steps and active minutes are half each: suggest whichever is still short.
            let steps = min(max(targets.steps - day.steps, 0), 2_000)
            if steps > 0 {
                let gain = points(Double(steps) / Double(max(targets.steps, 1)) / 2)
                return WellnessTip(
                    pillar: .move,
                    message: "A short walk of about \(steps) steps could raise your Move score by about \(gain) points."
                )
            }
            let minutes = min(max(targets.activeMinutes - day.activeMinutes, 0), 15)
            let gain = points(Double(minutes) / Double(max(targets.activeMinutes, 1)) / 2)
            return WellnessTip(
                pillar: .move,
                message: "A \(minutes)-minute workout could raise your Move score by about \(gain) points."
            )
        case .eat:
            return eatTip(for: day, targets: targets)
        case .mind:
            let minutes = max(targets.mindfulMinutes - day.mindfulMinutes, 0)
            if day.mood == nil {
                return WellnessTip(
                    pillar: .mind,
                    message: minutes > 0
                        ? "Check in with your mood and take \(minutes) minutes of mindful breathing to raise your Mind score."
                        : "Check in with your mood to raise your Mind score."
                )
            }
            return WellnessTip(
                pillar: .mind,
                message: minutes > 0
                    ? "Taking \(minutes) minutes of mindful breathing could raise your Mind score."
                    // Mindful minutes are done, so only the mood is left.
                    : "Your mood is low today. A short walk or a call with a friend can help, then check in again."
            )
        }
    }

    /// Eat is calories, protein and water, a third each: the tip suggests the part worth the most
    /// points, so it never says "add 0 g of protein".
    private static func eatTip(for day: WellnessDay, targets: WellnessTargets) -> WellnessTip {
        let protein = min(max(targets.proteinGrams - day.proteinGrams, 0), 30)
        let proteinGain = points(Double(protein) / Double(max(targets.proteinGrams, 1)) / 3)
        let glasses = min(max(targets.waterGlasses - day.waterGlasses, 0), 2)
        let waterGain = points(Double(glasses) / Double(max(targets.waterGlasses, 1)) / 3)

        if proteinGain >= waterGain, protein > 0 {
            return WellnessTip(
                pillar: .eat,
                message: "Adding \(protein) g of protein to your next meal could raise your Eat score by about \(proteinGain) points."
            )
        }
        if glasses > 0 {
            return WellnessTip(
                pillar: .eat,
                message: "Drinking \(glasses) more glasses of water could raise your Eat score by about \(waterGain) points."
            )
        }
        // Protein and water are done, so the calories are off the target.
        return WellnessTip(
            pillar: .eat,
            message: day.caloriesEaten == 0
                ? "Log your meals today so your Eat score can count your calories."
                : "Keeping your next meal light could bring your calories closer to your target."
        )
    }

    /// Morning until 12:00, afternoon until 17:00, then evening.
    static func dayPart(at date: Date, calendar: Calendar = .current) -> DayPart {
        switch calendar.component(.hour, from: date) {
        case 5..<12: .morning
        case 12..<17: .afternoon
        default: .evening
        }
    }

    /// The heat banner shows from a "feels like" temperature of 38 °C.
    static let heatWarningCelsius = 38.0
}
