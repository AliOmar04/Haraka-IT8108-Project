import Foundation
import Testing
@testable import Haraka

// Unit tests for Feature 3 · Home, Wellness Score & Quick Log: the pillar scores, the AI tip,
// the Quick Log sentence reader and the shared wellness store (logging and Undo).

/// A fixed clock (8 PM, so the greeting is "evening") and stores that use it.
@MainActor
private enum Fixture {
    static let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 20)) ?? .now

    static func store() async -> WellnessStore {
        let store = WellnessStore(service: MockWellnessService(now: now), now: { now })
        await store.load()
        return store
    }

    /// A day that meets every target exactly.
    static var perfectDay: WellnessDay {
        let targets = WellnessTargets.standard
        return WellnessDay(
            date: Calendar.current.startOfDay(for: now),
            steps: targets.steps,
            activeMinutes: targets.activeMinutes,
            caloriesEaten: targets.calories,
            proteinGrams: targets.proteinGrams,
            waterGlasses: targets.waterGlasses,
            sleepMinutes: targets.sleepMinutes,
            mood: .great,
            mindfulMinutes: targets.mindfulMinutes
        )
    }
}

@MainActor
struct WellnessMathTests {

    @Test func meetingEveryTargetScores100() {
        let scores = WellnessMath.scores(for: Fixture.perfectDay)

        #expect(scores == PillarScores(move: 100, eat: 100, rest: 100, mind: 100))
        #expect(scores.overall == 100)
    }

    @Test func anEmptyDayScoresZero() {
        let scores = WellnessMath.scores(for: WellnessDay(date: Fixture.now))

        #expect(scores.overall == 0)
    }

    @Test func overallIsTheAverageOfTheFourPillars() {
        // 25% each: (85 + 74 + 68 + 80) / 4 = 76.75, rounded to 77.
        #expect(PillarScores(move: 85, eat: 74, rest: 68, mind: 80).overall == 77)
    }

    @Test func goingOverATargetDoesNotScoreMoreThan100() {
        var day = Fixture.perfectDay
        day.steps = 30_000
        day.sleepMinutes = 720

        let scores = WellnessMath.scores(for: day)

        #expect(scores.move == 100)
        #expect(scores.rest == 100)
    }

    @Test func eatingFarAboveTheCalorieTargetLowersTheEatScore() {
        #expect(WellnessMath.calorieCloseness(1_950, target: 1_950) == 1)
        #expect(WellnessMath.calorieCloseness(2_925, target: 1_950) == 0.5)
        #expect(WellnessMath.calorieCloseness(3_900, target: 1_950) == 0)
    }

    @Test func moveIsHalfStepsHalfActiveMinutes() {
        var day = WellnessDay(date: Fixture.now)
        day.steps = 4_000 // half the 8,000 target
        day.activeMinutes = 30 // the whole target

        #expect(WellnessMath.scores(for: day).move == 75)
    }

    @Test func mindUsesMindfulMinutesUntilTheMemberChecksIn() {
        var day = WellnessDay(date: Fixture.now)
        day.mindfulMinutes = 10

        #expect(WellnessMath.scores(for: day).mind == 100)

        day.mood = .awful
        #expect(WellnessMath.scores(for: day).mind == 50)
    }

    @Test func todaysSavedWorkoutsCountTowardsMove() {
        let day = WellnessDay(date: Calendar.current.startOfDay(for: Fixture.now))
        let todayWorkout = CompletedWorkout(
            name: "Upper Body A", kind: .strength, startedAt: Fixture.now.addingTimeInterval(-3_600),
            duration: 1_800, calories: 210, exercises: []
        )
        let yesterdayWorkout = CompletedWorkout(
            name: "Run", kind: .outdoorRun, startedAt: Fixture.now.addingTimeInterval(-86_400),
            duration: 2_400, calories: 300, exercises: []
        )

        let counted = WellnessMath.including([todayWorkout, yesterdayWorkout], in: day)

        #expect(counted.activeMinutes == 30)
        #expect(counted.caloriesBurned == 210)
    }

    @Test func todaysDiaryFoodsCountTowardsEat() {
        // 100 kcal and 0.6 g of protein each: two of them are 1 g, not 1 + 1.
        let food = NutritionFood(id: "snack", name: "Snack", portion: "1 piece", values: NutritionValues(calories: 100, protein: 0.6))
        let day = WellnessDay(date: Calendar.current.startOfDay(for: Fixture.now), caloriesEaten: 90, proteinGrams: 8)
        let meals = [
            NutritionEntry(date: Fixture.now, slot: .snacks, serving: NutritionServing(food: food, count: 2)),
            NutritionEntry(date: Fixture.now.addingTimeInterval(-86_400), slot: .snacks, serving: NutritionServing(food: food)),
        ]

        let counted = WellnessMath.including(meals: meals, in: day)

        #expect(counted.caloriesEaten == 290, "Added to what was already logged, without yesterday's food")
        #expect(counted.proteinGrams == 9)
    }

    @Test func theTipTargetsTheWeakestPillar() {
        var day = Fixture.perfectDay
        day.sleepMinutes = 400 // 50 minutes short of 7 h 30 m

        let tip = WellnessMath.tip(for: day)

        #expect(tip.pillar == .rest)
        // At most half an hour earlier: 30 of 450 minutes ≈ 7 points.
        #expect(String(localized: tip.message).contains("30 minutes"))
        #expect(String(localized: tip.message).contains("7 points"))
    }

    // Sprint 2 testing found tips that said "0 steps", "0 g of protein" or "0 minutes" when that
    // part of the weakest pillar was already done.

    @Test func moveTipSuggestsAWorkoutWhenTheStepsAreDone() {
        var day = Fixture.perfectDay
        day.activeMinutes = 0

        let tip = WellnessMath.tip(for: day)
        let message = String(localized: tip.message)

        #expect(tip.pillar == .move)
        #expect(!message.contains(" 0 "))
        #expect(message.contains("15-minute workout"))
    }

    @Test func eatTipSuggestsWaterWhenTheProteinIsDone() {
        var day = Fixture.perfectDay
        day.waterGlasses = 0

        let tip = WellnessMath.tip(for: day)
        let message = String(localized: tip.message)

        #expect(tip.pillar == .eat)
        #expect(!message.contains(" 0 "))
        #expect(message.contains("2 more glasses of water"))
    }

    @Test func eatTipTalksAboutCaloriesWhenProteinAndWaterAreDone() {
        var day = Fixture.perfectDay
        day.caloriesEaten = 0

        let message = String(localized: WellnessMath.tip(for: day).message)

        #expect(message.contains("Log your meals"))
    }

    @Test func mindTipTalksAboutMoodWhenTheMindfulMinutesAreDone() {
        var day = Fixture.perfectDay
        day.mood = .awful

        let tip = WellnessMath.tip(for: day)
        let message = String(localized: tip.message)

        #expect(tip.pillar == .mind)
        #expect(!message.contains(" 0 "))
        #expect(message.contains("mood"))
    }

    @Test func greetingFollowsTheTimeOfDay() {
        let calendar = Calendar.current
        func at(_ hour: Int) -> Date {
            calendar.date(bySettingHour: hour, minute: 0, second: 0, of: Fixture.now) ?? Fixture.now
        }

        #expect(WellnessMath.dayPart(at: at(8)) == .morning)
        #expect(WellnessMath.dayPart(at: at(13)) == .afternoon)
        #expect(WellnessMath.dayPart(at: at(20)) == .evening)
        #expect(WellnessMath.dayPart(at: at(2)) == .evening)
    }
}

@MainActor
struct SleepDurationTests {

    @Test func theWheelGoesFromZeroTo24HoursInHalfHours() {
        #expect(SleepDuration.options.first == 0)
        #expect(SleepDuration.options.last == 1_440)
        #expect(SleepDuration.options.count == 49)
        #expect(zip(SleepDuration.options, SleepDuration.options.dropFirst()).allSatisfy { $1 - $0 == 30 })
    }

    @Test(arguments: [(0, 0), (400, 390), (405, 420), (450, 450), (1_440, 1_440), (2_000, 1_440), (-30, 0)])
    func theWheelOpensOnTheClosestHalfHour(_ minutes: Int, _ expected: Int) {
        #expect(SleepDuration.closest(to: minutes) == expected)
    }

    @Test(arguments: [0, 30, 180, 480, 600, 720, 1_440])
    func theChosenDurationIsSaved(_ minutes: Int) async throws {
        let service = MockWellnessService(now: Fixture.now)
        let store = WellnessStore(service: service, now: { Fixture.now })
        await store.load()

        try await store.log(QuickLogEntry(kind: .sleep(minutes: minutes)))

        let reloaded = WellnessStore(service: service, now: { Fixture.now })
        await reloaded.load()
        #expect(reloaded.today.sleepMinutes == minutes)
    }
}

@MainActor
struct QuickLogParserTests {

    @Test(arguments: [
        ("I drank 2 glasses", QuickLogEntry.Kind.water(glasses: 2)),
        ("one glass of water", .water(glasses: 1)),
        ("water", .water(glasses: 1)),
        ("slept 7.5 hours", .sleep(minutes: 450)),
        ("Slept 7h", .sleep(minutes: 420)),
        ("slept 45 minutes", .sleep(minutes: 45)),
        ("8,000 steps", .steps(8_000)),
        ("feeling great", .mood(.great)),
        ("I feel tired", .mood(.low)),
    ])
    func understandsShortSentences(_ text: String, _ expected: QuickLogEntry.Kind) {
        #expect(QuickLogParser.parse(text) == expected)
    }

    @Test func aWalkEstimatesItsSteps() {
        guard case .walk(_, let minutes, let steps) = QuickLogParser.parse("walked 20 minutes") else {
            Issue.record("Expected a walk")
            return
        }
        #expect(minutes == 20)
        #expect(steps == 20 * QuickLogParser.stepsPerWalkingMinute)
    }

    @Test func hoursAndMinutesAreAddedTogether() {
        #expect(QuickLogParser.parse("slept 7 hours 30 minutes") == .sleep(minutes: 450))
        guard case .walk(_, let minutes, _) = QuickLogParser.parse("walked 1 hour 30 minutes") else {
            Issue.record("Expected a walk")
            return
        }
        #expect(minutes == 90)
    }

    @Test(arguments: ["I took a nap", "played badminton"])
    func moodWordsInsideOtherWordsAreIgnored(_ text: String) {
        #expect(QuickLogParser.parse(text) == nil)
    }

    @Test func notGoodIsNotLoggedAsGood() {
        #expect(QuickLogParser.parse("feeling not good") != .mood(.good))
        #expect(QuickLogParser.parse("feeling not good") == .mood(.low))
        #expect(QuickLogParser.parse("not bad") == .mood(.okay))
        // The iPhone keyboard's curly apostrophe.
        #expect(QuickLogParser.parse("I don’t feel good") == .mood(.low))
        #expect(QuickLogParser.parse("I don't feel good") == .mood(.low))
    }

    @Test func numbersStuckToTheirUnitAreRead() {
        #expect(QuickLogParser.parse("slept 7.5hrs") == .sleep(minutes: 450))
        #expect(QuickLogParser.parse("I drank 2 glasses.") == .water(glasses: 2))
    }

    // Sentences that Sprint 2 testing found were read wrongly.
    @Test(arguments: [
        ("slept 7h30", QuickLogEntry.Kind.sleep(minutes: 450)),
        ("slept 7:30", .sleep(minutes: 450)),
        ("slept 7 hours 30", .sleep(minutes: 450)),
        ("slept 8 hours last night after 2 coffees", .sleep(minutes: 480)),
        ("my sleep was bad", .mood(.low)),
        ("had a really good walk", .mood(.good)),
    ])
    func sprint2Findings(_ text: String, _ expected: QuickLogEntry.Kind) {
        #expect(QuickLogParser.parse(text) == expected)
    }

    @Test func aWalkInKilometresIsTurnedIntoMinutes() {
        guard case .walk(_, let minutes, _) = QuickLogParser.parse("walked 2 km") else {
            Issue.record("Expected a walk")
            return
        }
        #expect(minutes == 24, "About 12 minutes per kilometre")
    }

    @Test(arguments: [
        ("I ran 2km", "Run · 2 km", 13),
        ("ran 2 km", "Run · 2 km", 13),
        ("I ran 2 km in 15 minutes", "Run · 2 km", 15),
        ("morning run 5k", "Run · 5 km", 33),
        ("jogged 1.5 km", "Run · 1.5 km", 10),
        ("ran 800m", "Run · 0.8 km", 5),
        ("ran 5 km in 28:30", "Run · 5 km", 29),
        ("ran 1 km in 3:50", "Run · 1 km", 4),
        ("ran 10 km in 1:05", "Run · 10 km", 65),
        ("ran 21 km in 2:05:30", "Run · 21 km", 126),
        ("ran 28:30", "Run · 29 min", 29),
        ("ran 1:30", "Run · 90 min", 90),
        ("went running for 20 minutes", "Run · 20 min", 20),
        ("ran 30", "Run · 30 min", 30),
    ])
    func aRunIsLoggedAsARun(_ text: String, _ expectedName: String, _ expectedMinutes: Int) {
        guard case .walk(let name, let minutes, let steps) = QuickLogParser.parse(text) else {
            Issue.record("Expected a run")
            return
        }
        #expect(name == expectedName)
        #expect(minutes == expectedMinutes)
        #expect(steps == expectedMinutes * QuickLogParser.stepsPerRunningMinute)
    }

    @Test(arguments: [("walked 2 km in 30 minutes", 30), ("walked 20m", 20), ("walked 2 miles", 39)])
    func aWalkUsesItsTimeBeforeItsDistance(_ text: String, _ expectedMinutes: Int) {
        guard case .walk(_, let minutes, _) = QuickLogParser.parse(text) else {
            Issue.record("Expected a walk")
            return
        }
        #expect(minutes == expectedMinutes)
    }

    @Test(arguments: [
        ("10k steps", QuickLogEntry.Kind.steps(10_000)),
        ("walked 5,000 steps", .steps(5_000)),
        ("steps 8000", .steps(8_000)),
        ("drank 1 litre of water", .water(glasses: 4)),
        ("1.5L water", .water(glasses: 6)),
        ("drank 500 ml", .water(glasses: 2)),
        ("a bottle of water", .water(glasses: 2)),
        ("drank 2 big glasses", .water(glasses: 2)),
        ("drank water 10 minutes ago", .water(glasses: 1)),
        ("drank 2 glasses after walking", .water(glasses: 2)),
        ("slept 7 and a half hours", .sleep(minutes: 450)),
        ("slept 7 hours and a half", .sleep(minutes: 450)),
        ("slept 7 hours and 30 minutes", .sleep(minutes: 450)),
        ("slept 7 hours after my run", .sleep(minutes: 420)),
        ("after my run I slept 7 hours", .sleep(minutes: 420)),
        ("slept 480m", .sleep(minutes: 480)),
        ("slept 7:30 last night", .sleep(minutes: 450)),
        ("meditated 120m", .mindful(minutes: 120)),
        ("meditated 10 minutes", .mindful(minutes: 10)),
        ("I'm stressed", .mood(.low)),
        ("feeling sick", .mood(.low)),
        ("not stressed", .mood(.okay)),
    ])
    func amountsAreReadWithTheirUnit(_ text: String, _ expected: QuickLogEntry.Kind) {
        #expect(QuickLogParser.parse(text) == expected)
    }

    @Test(arguments: [
        ("cycled 5 km", "Bike ride · 5 km", 20),
        ("gym 45 minutes", "Workout · 45 min", 45),
        ("gym 120m", "Workout · 120 min", 120),
        ("worked out for an hour", "Workout · 60 min", 60),
        ("swam 30 minutes", "Swim · 30 min", 30),
        ("yoga 20 minutes", "Yoga · 20 min", 20),
    ])
    func otherExerciseCountsItsMinutesButNoSteps(_ text: String, _ name: String, _ minutes: Int) {
        #expect(QuickLogParser.parse(text) == .walk(name: name, minutes: minutes, steps: 0))
    }

    @Test(arguments: [
        ("walked half an hour", 30), ("walked an hour and a half", 90), ("couldn't sleep so I walked 20 minutes", 20),
    ])
    func walksInWordsAreRead(_ text: String, _ minutes: Int) {
        let steps = minutes * QuickLogParser.stepsPerWalkingMinute
        #expect(QuickLogParser.parse(text) == .walk(name: "Walk · \(minutes) min", minutes: minutes, steps: steps))
    }

    @Test(arguments: [
        "ran 5 km and drank 2 glasses", "ran 2 km and walked 10 minutes", "slept 8 hours and walked 20 minutes",
        "walked 20 minutes and drank water", "10k steps and 3 glasses of water",
    ])
    func twoThingsAreAskedForOneAtATime(_ text: String) {
        #expect(QuickLogParser.read(text) == .moreThanOne)
    }

    @Test(arguments: ["I ate chicken", "drank 2 coffees", "a glass of milk", "had a great breakfast"])
    func foodAndOtherDrinksGoToTheMealTile(_ text: String) {
        #expect(QuickLogParser.read(text) == .meal)
    }

    @Test(arguments: ["slept at 11 pm", "slept at 11:30", "gym 3 times", "ran a half marathon", "ran 3 days ago", "ran 99999999999999999999 km"])
    func numbersThatAreNotAnAmountAreNotLogged(_ text: String) {
        #expect(QuickLogParser.read(text) == .unknown)
    }

    @Test(arguments: ["", "hello", "running late", "slept well", "500 glasses", "steps"])
    func ignoresWhatItCannotUnderstand(_ text: String) {
        // "slept well" has no number, "500 glasses" is not a realistic amount.
        #expect(QuickLogParser.parse(text) == nil)
    }
}

@MainActor
struct WellnessStoreTests {

    @Test func loadsThirtyDaysEndingToday() async {
        let store = await Fixture.store()

        #expect(store.days.count == 30)
        #expect(Calendar.current.isDate(store.today.date, inSameDayAs: Fixture.now))
        #expect(store.today.steps == 6_240)
        #expect(store.trend(.week, including: [], meals: []).count == 7)
        #expect(store.dayPart == .evening)
        #expect(store.isHot)
    }

    /// The member's day, the trend and a corrected or deleted meal always agree with the diary.
    @Test func theEatScoreFollowsTheNutritionDiary() async throws {
        let store = await Fixture.store()
        let machboos = try #require(NutritionFood.catalog.first { $0.id == "machboos" })
        let meal = NutritionEntry(date: Fixture.now, slot: .lunch, serving: NutritionServing(food: machboos))
        let yesterday = NutritionEntry(
            date: Fixture.now.addingTimeInterval(-86_400), slot: .lunch, serving: NutritionServing(food: machboos)
        )

        #expect(store.scores(for: store.today(including: [], meals: [])).eat == 78)
        #expect(store.scores(for: store.today(including: [], meals: [meal])).eat == 80)
        #expect(store.today.caloriesEaten == 1_840, "The diary's calories aren't saved a second time")

        let before = store.trend(.week, including: [], meals: [])
        let after = store.trend(.week, including: [], meals: [yesterday])
        #expect(before[5].score != after[5].score, "An earlier day counts its own meals")
        #expect(before[6].score == after[6].score)
    }

    @Test func loggingWaterAddsAGlassAndUndoRemovesIt() async throws {
        let store = await Fixture.store()
        let before = store.today.waterGlasses

        try await store.log(QuickLogEntry(kind: .water(glasses: 1)))
        #expect(store.today.waterGlasses == before + 1)
        #expect(store.lastLogged != nil)

        try await store.undoLastLog()
        #expect(store.today.waterGlasses == before)
        #expect(store.lastLogged == nil)
    }

    @Test func undoOnlyReversesTheLatestEntry() async throws {
        let store = await Fixture.store()
        let water = store.today.waterGlasses

        try await store.log(QuickLogEntry(kind: .water(glasses: 1)))
        try await store.log(QuickLogEntry(kind: .mood(.great)))
        try await store.undoLastLog()

        #expect(store.today.waterGlasses == water + 1, "The first entry stays logged")
        #expect(store.today.mood == .good, "The sample mood comes back")

        // Nothing left to undo.
        try await store.undoLastLog()
        #expect(store.today.waterGlasses == water + 1)
    }

    @Test func loggedEntriesAreSaved() async throws {
        let service = MockWellnessService(now: Fixture.now)
        let store = WellnessStore(service: service, now: { Fixture.now })
        await store.load()

        try await store.log(QuickLogEntry(kind: .sleep(minutes: 480)))

        // A new store reading the same service sees the change.
        let reloaded = WellnessStore(service: service, now: { Fixture.now })
        await reloaded.load()
        #expect(reloaded.today.sleepMinutes == 480)
    }

    @Test func loggingRaisesTheScore() async throws {
        let store = await Fixture.store()
        let before = store.scores(for: store.today).overall

        try await store.log(QuickLogEntry(kind: .walk(name: "Walk", minutes: 30, steps: 2_000)))

        #expect(store.scores(for: store.today).overall > before)
    }

    @Test func fastTapsAllCount() async throws {
        let service = SlowWellnessService(saved: WellnessDay(date: Calendar.current.startOfDay(for: Fixture.now)))
        let store = WellnessStore(service: service, now: { Fixture.now })
        await store.load()

        async let first: Void = store.log(QuickLogEntry(kind: .water(glasses: 1)))
        async let second: Void = store.log(QuickLogEntry(kind: .water(glasses: 1)))
        async let third: Void = store.log(QuickLogEntry(kind: .water(glasses: 1)))
        _ = try await (first, second, third)

        #expect(service.saved.waterGlasses == 3)
        #expect(store.today.waterGlasses == 3)

        try await store.undoLastLog()
        #expect(service.saved.waterGlasses == 2, "Undo takes back only the last tap")
    }

    @Test func loggingBeforeTheDayLoadsKeepsWhatWasSaved() async throws {
        let service = SlowWellnessService(saved: Fixture.perfectDay)
        let store = WellnessStore(service: service, now: { Fixture.now })

        // The screen is still loading when the member taps Water.
        async let loading: Void = store.load()
        try await store.log(QuickLogEntry(kind: .water(glasses: 1)))
        await loading

        #expect(service.saved.steps == Fixture.perfectDay.steps)
        #expect(service.saved.sleepMinutes == Fixture.perfectDay.sleepMinutes)
        #expect(service.saved.waterGlasses == Fixture.perfectDay.waterGlasses + 1)
        #expect(store.today == service.saved)
    }

    @Test func aRefreshWhileSavingKeepsTheNewEntry() async throws {
        let service = SlowWellnessService(saved: WellnessDay(date: Calendar.current.startOfDay(for: Fixture.now)))
        let store = WellnessStore(service: service, now: { Fixture.now })
        await store.load()

        async let logging: Void = store.log(QuickLogEntry(kind: .water(glasses: 1)))
        async let refreshing: Void = store.load()
        _ = try await (logging, refreshing)

        #expect(store.today.waterGlasses == 1)
    }

    @Test func nothingIsSavedWhenTheDayCannotBeLoaded() async {
        let service = SlowWellnessService(saved: Fixture.perfectDay, failsToLoad: true)
        let store = WellnessStore(service: service, now: { Fixture.now })
        await store.load()

        await #expect(throws: WellnessStoreError.dayNotLoaded) {
            try await store.log(QuickLogEntry(kind: .water(glasses: 1)))
        }
        #expect(service.saved == Fixture.perfectDay)

        // Back online: the next tap loads the day first, then logs.
        service.failsToLoad = false
        try? await store.log(QuickLogEntry(kind: .water(glasses: 1)))
        #expect(service.saved.steps == Fixture.perfectDay.steps)
        #expect(service.saved.waterGlasses == Fixture.perfectDay.waterGlasses + 1)
    }

    @Test func aFailedLoadCanBeRetried() async {
        let store = WellnessStore(service: FailingWellnessService(), now: { Fixture.now })
        await store.load()

        #expect(store.hasLoaded)
        #expect(store.didFailToLoad)
    }
}

/// Answers after a moment, like the real database, so taps can overlap.
private final class SlowWellnessService: WellnessService {
    struct Failure: Error {}

    private(set) var saved: WellnessDay
    var failsToLoad: Bool

    init(saved: WellnessDay, failsToLoad: Bool = false) {
        self.saved = saved
        self.failsToLoad = failsToLoad
    }

    func days(endingAt date: Date, count: Int) async throws -> [WellnessDay] {
        let answer = saved
        try await Task.sleep(for: .milliseconds(50))
        if failsToLoad { throw Failure() }
        return [answer]
    }

    func context(at date: Date) async throws -> WellnessContext {
        WellnessContext(feelsLikeCelsius: nil, habits: nil, logAgain: [])
    }

    func save(_ day: WellnessDay) async throws {
        try await Task.sleep(for: .milliseconds(50))
        saved = day
    }
}

/// A service that always fails, for the error state.
private struct FailingWellnessService: WellnessService {
    struct Failure: Error {}

    func days(endingAt date: Date, count: Int) async throws -> [WellnessDay] { throw Failure() }
    func context(at date: Date) async throws -> WellnessContext { throw Failure() }
    func save(_ day: WellnessDay) async throws { throw Failure() }
}

/// Gives the next temperature each time it is asked.
private final class ChangingWeather: WellnessService {
    var celsius: Double?
    func days(endingAt date: Date, count: Int) async throws -> [WellnessDay] { [] }
    func save(_ day: WellnessDay) async throws {}
    func context(at date: Date) async throws -> WellnessContext {
        WellnessContext(feelsLikeCelsius: celsius, habits: nil, logAgain: [])
    }
}

@MainActor
struct WeatherTests {
    @Test func readsTheFeelsLikeTemperature() {
        let answer = #"{"latitude":26.2,"current":{"time":"2026-12-30T16:30","interval":900,"apparent_temperature":19.5}}"#
        #expect(OpenMeteoWeatherService.feelsLike(from: Data(answer.utf8)) == 19.5)
    }

    @Test(arguments: ["", "{}", #"{"error":true}"#, #"{"current":{}}"#, #"{"current":{"apparent_temperature":900}}"#])
    func anAnswerWithoutAUsableTemperatureIsIgnored(answer: String) {
        #expect(OpenMeteoWeatherService.feelsLike(from: Data(answer.utf8)) == nil)
    }

    @Test func theTemperatureIsKeptForHalfAnHour() {
        let loaded = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(OpenMeteoWeatherService.isFresh(loaded, at: loaded.addingTimeInterval(60)))
        #expect(!OpenMeteoWeatherService.isFresh(loaded, at: loaded.addingTimeInterval(31 * 60)))
        #expect(!OpenMeteoWeatherService.isFresh(loaded, at: loaded.addingTimeInterval(-60)), "The clock was changed")
    }

    @Test func theHeatBannerFollowsTheWeather() async {
        let service = ChangingWeather()
        let store = WellnessStore(service: service)
        await store.load()
        #expect(!store.isHot, "No weather, no banner")
        service.celsius = 41
        await store.refreshContext()
        #expect(store.isHot)
        service.celsius = 19.5
        await store.refreshContext()
        #expect(!store.isHot)
    }
}
