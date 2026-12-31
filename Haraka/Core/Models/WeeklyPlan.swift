import Foundation

// AI Weekly Plan (Feature 2 · Screen 2.2). A week of workouts, steps and nutrition targets.
//
// Haraka AI writes the plan as JSON (`WeeklyPlanDraft`). `WeeklyPlanRules` never trusts it: every
// number is kept inside safe limits and the week always has rest, whatever the model answered.
// Without a model, `WeeklyPlanMaker` builds the plan on the phone. Plain logic, covered by `WeeklyPlanTests`.

enum PlanActivity: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case strength
    case cardio
    case hiit
    case yoga
    case recovery
    case rest

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .strength: "Strength"
        case .cardio: "Cardio"
        case .hiit: "HIIT"
        case .yoga: "Yoga & Mobility"
        case .recovery: "Active Recovery"
        case .rest: "Rest Day"
        }
    }

    /// The day's name when the model didn't give a usable one.
    var defaultName: String { String(localized: title) }

    /// Training days; the others let the body recover.
    var isTraining: Bool { self != .recovery && self != .rest }

    var symbol: AppSymbol {
        switch self {
        case .strength: .train
        case .cardio: .outdoorRun
        case .hiit: .move
        case .yoga: .mind
        case .recovery: .walk
        case .rest: .rest
        }
    }

    var pillar: Pillar {
        switch self {
        case .strength, .cardio, .hiit: .move
        case .yoga: .mind
        case .recovery, .rest: .rest
        }
    }

    /// The quick-start workout (Feature 4) that Start opens, or nil when there is nothing to start.
    var workoutKind: WorkoutKind? {
        switch self {
        case .strength: .strength
        case .cardio: .outdoorRun
        case .hiit: .hiit
        case .yoga: .yoga
        case .recovery, .rest: nil
        }
    }
}

enum PlanIntensity: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case light
    case moderate
    case hard

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .light: "Light"
        case .moderate: "Moderate"
        case .hard: "Hard"
        }
    }
}

enum PlanTime: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case morning
    case evening

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .morning: "Morning"
        case .evening: "After 7 PM"
        }
    }
}

/// One day of the plan.
struct PlanDay: Identifiable, Hashable, Sendable, Codable {
    /// The start of the day.
    var date: Date
    var activity: PlanActivity
    var name: String
    /// 0 on a rest day.
    var minutes: Int
    var intensity: PlanIntensity
    var time: PlanTime
    var steps: Int

    var id: Date { date }
}

struct WeeklyPlan: Hashable, Sendable, Codable {
    var id = UUID()
    /// Seven days in a row, starting on the day the plan was made.
    var days: [PlanDay]
    var calories: Int
    var proteinGrams: Int
    var waterGlasses: Int
    /// "Why this plan?"
    var reason: String
    var source: AIReplySource
    var isAccepted = false
    /// The coach the member sent the plan to, if they did.
    var sentToCoach: String?

    func day(on date: Date, calendar: Calendar = .current) -> PlanDay? {
        days.first { calendar.isDate($0.date, inSameDayAs: date) }
    }

    /// Litres, at 250 ml a glass. The card shows both.
    var waterLitres: Double { Double(waterGlasses) * 0.25 }
}

/// What the plan is based on. Only the allowed sources are filled in by `WeeklyPlanMaker.input`.
struct WeeklyPlanInput: Sendable {
    var startDate: Date
    var profile = HealthProfile()
    /// Averages of the last week, or nil when there is no data or the member doesn't share it.
    var averageSteps: Int?
    var averageSleepMinutes: Int?
    var feelsLikeCelsius: Double?
    var targets: WellnessTargets = .standard
    var settings = AISettings()
    /// Goes up with every Regenerate, so the next plan is different.
    var variation = 0

    var isHot: Bool { (feelsLikeCelsius ?? 0) >= WellnessMath.heatWarningCelsius }
    /// The member asked for low-impact or adaptive workouts on Screen 1.3.
    var needsLowImpact: Bool { profile.accessibilityNeed != .none }
    var isUnder18: Bool { (profile.age ?? 18) < 18 }
}

/// The plan exactly as the model writes it. Everything is optional or a plain string, because the
/// model can leave things out; `WeeklyPlanRules` decides what is usable.
struct WeeklyPlanDraft: Decodable {
    struct Day: Decodable {
        var activity: String?
        var name: String?
        var minutes: Int?
        var intensity: String?
        var time: String?
        var steps: Int?
    }

    var days: [Day]
    var calories: Int?
    var protein: Int?
    var water: Int?
    var why: String?

    /// Reads the model's answer. Models sometimes wrap JSON in ``` fences, so only the part from
    /// the first { to the last } is read.
    static func read(_ text: String) -> WeeklyPlanDraft? {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end else { return nil }
        return try? JSONDecoder().decode(WeeklyPlanDraft.self, from: Data(text[start...end].utf8))
    }
}

/// The limits every plan must respect, whoever wrote it.
enum WeeklyPlanRules {
    static let dayCount = 7
    static let maximumTrainingDays = 5
    static let steps = 2_000...15_000
    static let trainingMinutes = 10...60
    static let recoveryMinutes = 5...30
    static let protein = 50...180
    static let water = 6...14
    static let maximumNameLength = 40
    /// "Why this plan?" is two short sentences at most, so members read it.
    static let maximumReasonLength = 150

    /// Never a very low-calorie plan, and a higher minimum for members who are still growing.
    static func calories(for input: WeeklyPlanInput) -> ClosedRange<Int> {
        input.isUnder18 ? 2_000...3_200 : 1_500...3_200
    }

    /// Turns the model's draft into a safe plan, or nil when it can't be used (not seven days, or an
    /// unknown activity).
    static func plan(
        from draft: WeeklyPlanDraft, input: WeeklyPlanInput, source: AIReplySource, calendar: Calendar = .current
    ) -> WeeklyPlan? {
        guard draft.days.count == dayCount else { return nil }
        let start = calendar.startOfDay(for: input.startDate)
        let fallback = WeeklyPlanMaker.plan(for: input, calendar: calendar)

        var days: [PlanDay] = []
        for (index, item) in draft.days.enumerated() {
            guard let activity = item.activity.flatMap({ PlanActivity(rawValue: $0.lowercased()) }) else { return nil }
            days.append(PlanDay(
                date: calendar.date(byAdding: .day, value: index, to: start) ?? start,
                activity: activity,
                name: cleanName(item.name) ?? activity.defaultName,
                minutes: item.minutes ?? 30,
                intensity: item.intensity.flatMap { PlanIntensity(rawValue: $0.lowercased()) } ?? .moderate,
                time: item.time.flatMap { PlanTime(rawValue: $0.lowercased()) } ?? .evening,
                steps: item.steps ?? input.targets.steps
            ))
        }

        let reason = draft.why.flatMap { AIGuard.checkedReply($0) }.flatMap { shortReason($0) }.flatMap { praises($0) ? nil : $0 }
        return WeeklyPlan(
            days: withEnoughRest(days.map { safe($0, input: input) }),
            calories: clamp(draft.calories ?? fallback.calories, calories(for: input)),
            proteinGrams: clamp(draft.protein ?? fallback.proteinGrams, protein),
            waterGlasses: clamp(draft.water ?? fallback.waterGlasses, water),
            reason: reason ?? fallback.reason,
            source: source
        )
    }

    /// Whether the reason praises the member. The model sometimes does, even when nothing was logged,
    /// so the app's own reason is shown instead.
    static func praises(_ text: String) -> Bool {
        let words = #"\b(fantastic|great|amazing|excellent|awesome|impressive|well done|good job|good start|keep it up|congratulations|proud)\b"#
        return text.range(of: words, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// The first two sentences of the model's reason, or only the first when two are too long. Nil when
    /// even one is too long to read at a glance.
    static func shortReason(_ text: String) -> String? {
        var rest = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var sentences: [String] = []
        // A full stop inside a number, such as "6.5 hours", doesn't end the sentence.
        while !rest.isEmpty, sentences.count < 2 {
            let end = rest.range(of: #"[.!?](?=\s|$)"#, options: .regularExpression)?.upperBound ?? rest.endIndex
            sentences.append(String(rest[..<end]))
            rest = String(rest[end...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let both = sentences.joined(separator: " ")
        return [both, sentences.first ?? ""].first { !$0.isEmpty && $0.count <= maximumReasonLength }
    }

    /// One day inside the limits. Also used when the member edits a day.
    static func safe(_ day: PlanDay, input: WeeklyPlanInput) -> PlanDay {
        var day = day
        day.steps = clamp(day.steps, steps)

        if input.needsLowImpact {
            if day.activity == .hiit {
                day.activity = .yoga
                day.name = PlanActivity.yoga.defaultName
            }
            if day.intensity == .hard { day.intensity = .moderate }
        }

        switch day.activity {
        case .rest:
            day.minutes = 0
            day.intensity = .light
        case .recovery:
            day.minutes = clamp(day.minutes, recoveryMinutes)
            day.intensity = .light
        case .strength, .cardio, .hiit, .yoga:
            day.minutes = clamp(day.minutes, trainingMinutes)
        }

        // Outside in the heat only after sunset.
        if input.isHot { day.time = .evening }
        return day
    }

    /// At most five training days, so every week has at least two days to recover. The latest
    /// training days are eased first.
    static func withEnoughRest(_ days: [PlanDay]) -> [PlanDay] {
        var days = days
        var trainingCount = days.filter(\.activity.isTraining).count
        for index in days.indices.reversed() where trainingCount > maximumTrainingDays && days[index].activity.isTraining {
            days[index].activity = .recovery
            days[index].name = PlanActivity.recovery.defaultName
            days[index].minutes = 10
            days[index].intensity = .light
            trainingCount -= 1
        }
        return days
    }

    private static func cleanName(_ name: String?) -> String? {
        guard let name else { return nil }
        let clean = AIGuard.sanitized(name).replacingOccurrences(of: "\n", with: " ")
        guard !clean.isEmpty, AIGuard.checkedReply(clean) != nil else { return nil }
        return String(clean.prefix(maximumNameLength))
    }

    private static func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}

/// Builds a plan on the phone, and the facts the model gets.
enum WeeklyPlanMaker {
    /// The last week and the profile, without the data the member switched off on Screen 2.3.
    static func input(
        startDate: Date,
        profile: HealthProfile,
        recentDays: [WellnessDay],
        targets: WellnessTargets,
        feelsLikeCelsius: Double?,
        settings: AISettings,
        variation: Int = 0
    ) -> WeeklyPlanInput {
        let week = recentDays.suffix(7)
        let steps = week.map(\.steps).filter { $0 > 0 }
        let sleep = week.map(\.sleepMinutes).filter { $0 > 0 }
        return WeeklyPlanInput(
            startDate: startDate,
            profile: profile,
            averageSteps: settings.allows(.activity) ? average(steps) : nil,
            averageSleepMinutes: settings.allows(.sleepAndMood) ? average(sleep) : nil,
            feelsLikeCelsius: settings.allows(.weather) ? feelsLikeCelsius : nil,
            targets: targets,
            settings: settings,
            variation: variation
        )
    }

    static func plan(for input: WeeklyPlanInput, calendar: Calendar = .current) -> WeeklyPlan {
        let start = calendar.startOfDay(for: input.startDate)
        let week = activities(for: input)
        let steps = stepTarget(for: input)
        let minutes = switch input.profile.activityLevel {
        case .low: 20
        case .moderate: 30
        case .high: 45
        }

        let days = week.enumerated().map { index, activity in
            let day = PlanDay(
                date: calendar.date(byAdding: .day, value: index, to: start) ?? start,
                activity: activity,
                name: name(of: activity, index: index, variation: input.variation),
                minutes: activity == .recovery ? 10 : minutes,
                intensity: input.profile.activityLevel == .low ? .light : .moderate,
                time: input.isHot || input.profile.ramadanMode ? .evening : .morning,
                steps: activity.isTraining ? steps : max(steps - 1_000, WeeklyPlanRules.steps.lowerBound)
            )
            return WeeklyPlanRules.safe(day, input: input)
        }

        let calorieRange = WeeklyPlanRules.calories(for: input)
        return WeeklyPlan(
            days: days,
            calories: min(max(calorieTarget(for: input), calorieRange.lowerBound), calorieRange.upperBound),
            proteinGrams: input.profile.goals.contains(.buildMuscle) ? 140 : WellnessTargets.standard.proteinGrams,
            waterGlasses: input.isHot ? 10 : WellnessTargets.standard.waterGlasses,
            reason: reason(for: input),
            source: .offline
        )
    }

    /// The facts sent to the model. Never the name, email, exact age, height or weight.
    static func facts(for input: WeeklyPlanInput) -> String {
        let goals = input.profile.goals.map(\.rawValue).sorted().joined(separator: ", ")
        var lines = [
            "Goals: \(goals.isEmpty ? "general wellness" : goals).",
            "Current activity level: \(input.profile.activityLevel.rawValue).",
            "Age group: \(input.isUnder18 ? "under 18" : "adult").",
        ]
        if input.needsLowImpact { lines.append("Needs low-impact workouts: no jumping, no HIIT.") }
        if input.profile.ramadanMode { lines.append("Fasting for Ramadan: train after sunset, water at night.") }
        if let steps = input.averageSteps { lines.append("Average steps last week: \(steps).") }
        if let sleep = input.averageSleepMinutes { lines.append("Average sleep last week: \(sleep) minutes.") }
        if let feelsLike = input.feelsLikeCelsius { lines.append("Feels like \(Int(feelsLike.rounded())) °C outside.") }
        if input.variation > 0 { lines.append("This is version \(input.variation + 1): make it different from a usual plan.") }
        return lines.joined(separator: "\n")
    }

    // MARK: Offline rules

    /// Seven activities for the goal, moved round by one day for each Regenerate.
    static func activities(for input: WeeklyPlanInput) -> [PlanActivity] {
        let goals = input.profile.goals
        let base: [PlanActivity]
        if input.profile.activityLevel == .low {
            base = goals.contains(.buildMuscle)
                ? [.strength, .recovery, .cardio, .rest, .strength, .recovery, .rest]
                : [.cardio, .recovery, .strength, .rest, .yoga, .recovery, .rest]
        } else if goals.contains(.trainForRace) {
            base = [.cardio, .strength, .recovery, .cardio, .yoga, .cardio, .rest]
        } else if goals.contains(.buildMuscle) {
            base = [.strength, .recovery, .strength, .cardio, .rest, .strength, .recovery]
        } else if goals.contains(.reduceStress) || goals.contains(.sleepBetter) {
            base = [.yoga, .cardio, .recovery, .strength, .yoga, .recovery, .rest]
        } else {
            base = [.strength, .recovery, .hiit, .cardio, .rest, .strength, .recovery]
        }
        let shift = max(input.variation, 0) % base.count
        return Array(base[shift...] + base[..<shift])
    }

    /// About 1,000 steps more than last week, up to the member's target.
    static func stepTarget(for input: WeeklyPlanInput) -> Int {
        guard let average = input.averageSteps else { return input.targets.steps }
        let next = ((average + 1_000) / 500) * 500
        return min(max(next, 4_000), max(input.targets.steps, 4_000))
    }

    static func calorieTarget(for input: WeeklyPlanInput) -> Int {
        var calories = WellnessTargets.standard.calories
        if input.profile.goals.contains(.loseWeight) { calories -= 200 }
        if input.profile.goals.contains(.buildMuscle) || input.profile.goals.contains(.trainForRace) { calories += 250 }
        if input.profile.activityLevel == .high { calories += 200 }
        return calories
    }

    /// Two short sentences: what the week is for, and the fact that shaped it most.
    static func reason(for input: WeeklyPlanInput) -> String {
        let goal = WellnessGoal.allCases.first(where: input.profile.goals.contains)
        let purpose = goal.map { "This week is made to help you \(String(localized: $0.title).lowercased())." }
            ?? "This is a balanced week of training and rest."
        return purpose + " " + mainFact(for: input)
    }

    private static func mainFact(for input: WeeklyPlanInput) -> String {
        if input.isHot { return "Workouts are in the evening because of the heat." }
        if input.profile.ramadanMode { return "Workouts are after sunset for Ramadan." }
        if input.needsLowImpact { return "Workouts are low-impact, as you asked." }
        if let sleep = input.averageSleepMinutes, sleep < input.targets.sleepMinutes {
            return "Easy days help you catch up on sleep."
        }
        return "Easy days between workouts help you recover."
    }

    private static func name(of activity: PlanActivity, index: Int, variation: Int) -> String {
        switch activity {
        case .strength: ["Upper Body Strength", "Lower Body Strength", "Full Body Strength"][(index + variation) % 3]
        case .cardio: ["Easy Run or Walk", "Brisk Walk", "Steady Run"][(index + variation) % 3]
        case .hiit, .yoga, .recovery, .rest: activity.defaultName
        }
    }

    private static func average(_ values: [Int]) -> Int? {
        values.isEmpty ? nil : values.reduce(0, +) / values.count
    }

    // MARK: Sharing

    /// The plan as a chat message for the member's coach.
    static func message(for plan: WeeklyPlan) -> String {
        let days = plan.days.map { day in
            let weekday = day.date.formatted(.dateTime.weekday(.abbreviated))
            guard day.activity != .rest else { return "\(weekday): Rest" }
            return "\(weekday): \(day.name), \(day.minutes) min, \(String(localized: day.intensity.title).lowercased())"
        }
        return "Can you review my Haraka AI week plan?\n" + days.joined(separator: "\n")
            + "\nDaily: \(plan.calories) kcal, \(plan.proteinGrams) g protein, \(plan.waterGlasses) glasses of water"
    }
}
