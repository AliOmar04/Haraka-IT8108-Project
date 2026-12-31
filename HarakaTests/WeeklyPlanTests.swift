import Foundation
import Testing
@testable import Haraka

// Unit tests for Feature 2 · AI Weekly Plan (Screen 2.2) and AI Personalisation & Privacy
// (Screen 2.3): the limits every plan must respect, what is sent to the model, what is saved for
// each account, and that switched-off data is never used.

@MainActor
private enum PlanFixture {
    static let start = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 20)) ?? .now

    static func input(
        goals: Set<WellnessGoal> = [], age: Int? = 24, level: MemberActivityLevel = .moderate,
        need: AccessibilityNeed = .none, feelsLike: Double? = nil, variation: Int = 0
    ) -> WeeklyPlanInput {
        WeeklyPlanInput(
            startDate: start,
            profile: HealthProfile(goals: goals, age: age, activityLevel: level, accessibilityNeed: need),
            feelsLikeCelsius: feelsLike,
            variation: variation
        )
    }

    /// The model's JSON with the same day seven times.
    static func json(
        activity: String = "strength", name: String = "Upper Body", minutes: Int = 30, intensity: String = "moderate",
        time: String = "morning", steps: Int = 8_000, days: Int = 7, calories: Int = 1_950, why: String = "You want to move more."
    ) -> String {
        let day = """
            {"activity":"\(activity)","name":"\(name)","minutes":\(minutes),"intensity":"\(intensity)","time":"\(time)","steps":\(steps)}
            """
        let list = Array(repeating: day, count: days).joined(separator: ",")
        return "{\"days\":[\(list)],\"calories\":\(calories),\"protein\":120,\"water\":8,\"why\":\"\(why)\"}"
    }

    static func checked(_ json: String, _ input: WeeklyPlanInput) -> WeeklyPlan? {
        HarakaAI.checkedPlan(json, input: input, source: .cloud)
    }

    static func week() -> [WellnessDay] {
        (0..<7).map { offset in
            let date = Calendar.current.date(byAdding: .day, value: offset - 6, to: start) ?? start
            return WellnessDay(date: date, steps: 6_000, sleepMinutes: 400)
        }
    }
}

@MainActor
struct WeeklyPlanMakerTests {
    @Test(arguments: MemberActivityLevel.allCases, WellnessGoal.allCases)
    func everyOfflinePlanIsAWeekWithRest(level: MemberActivityLevel, goal: WellnessGoal) {
        for variation in 0..<8 {
            let plan = WeeklyPlanMaker.plan(for: PlanFixture.input(goals: [goal], level: level, variation: variation))
            let training = plan.days.filter { $0.activity.isTraining }.count
            #expect(plan.days.count == 7)
            #expect(training <= WeeklyPlanRules.maximumTrainingDays)
            #expect(training >= 3)
            #expect(plan.calories >= 1_500)
            #expect(!plan.reason.isEmpty)
            #expect(plan.reason.count <= WeeklyPlanRules.maximumReasonLength)
        }
    }

    @Test func theWeekStartsTodayAndHasSevenDifferentDays() {
        let plan = WeeklyPlanMaker.plan(for: PlanFixture.input())
        #expect(plan.days.first?.date == Calendar.current.startOfDay(for: PlanFixture.start))
        #expect(Set(plan.days.map(\.date)).count == 7)
    }

    @Test func regenerateGivesADifferentWeek() {
        let first = WeeklyPlanMaker.plan(for: PlanFixture.input())
        let second = WeeklyPlanMaker.plan(for: PlanFixture.input(variation: 1))
        #expect(first.days.map(\.activity) != second.days.map(\.activity))
    }

    @Test func heatMovesWorkoutsToTheEvening() {
        let plan = WeeklyPlanMaker.plan(for: PlanFixture.input(feelsLike: 41))
        #expect(plan.days.allSatisfy { $0.time == .evening })
        #expect(plan.reason.contains("heat"))
    }

    @Test func lowImpactMembersGetNoHIIT() {
        let plan = WeeklyPlanMaker.plan(for: PlanFixture.input(need: .lowImpact))
        #expect(!plan.days.contains { $0.activity == .hiit })
    }

    @Test func switchedOffDataIsNotInTheFacts() {
        var settings = AISettings()
        settings.allowedSources = [.meals]
        let input = WeeklyPlanMaker.input(
            startDate: PlanFixture.start, profile: HealthProfile(), recentDays: PlanFixture.week(),
            targets: .standard, feelsLikeCelsius: 41, settings: settings
        )
        #expect(input.averageSteps == nil)
        #expect(input.averageSleepMinutes == nil)
        #expect(input.feelsLikeCelsius == nil)
        let facts = WeeklyPlanMaker.facts(for: input)
        #expect(!facts.contains("6000"))
        #expect(!facts.contains("41"))
    }

    @Test func theFactsNeverHaveTheExactAgeHeightOrWeight() {
        var input = PlanFixture.input(goals: [.loseWeight])
        input.profile.age = 37
        input.profile.heightCm = 183
        input.profile.weightKg = 91
        let facts = WeeklyPlanMaker.facts(for: input)
        #expect(facts.contains("loseWeight"))
        #expect(!facts.contains("37"))
        #expect(!facts.contains("183"))
        #expect(!facts.contains("91"))
    }

    @Test func theMessageToTheCoachFitsInAChat() {
        let plan = WeeklyPlanMaker.plan(for: PlanFixture.input(goals: [.trainForRace], level: .high))
        #expect(WeeklyPlanMaker.message(for: plan).count <= ChatLogic.maxMessageLength)
    }
}

@MainActor
struct WeeklyPlanRulesTests {
    @Test func aGoodAnswerIsUsed() throws {
        let plan = try #require(PlanFixture.checked("```json\n" + PlanFixture.json() + "\n```", PlanFixture.input()))
        #expect(plan.source == .cloud)
        #expect(plan.days[0].name == "Upper Body")
        #expect(plan.reason == "You want to move more.")
        #expect(!plan.isAccepted)
    }

    @Test func theReasonIsAtMostTwoSentences() throws {
        let json = PlanFixture.json(why: "You slept 6.5 hours, so this week is easier. Workouts are in the evening. Your steps were great!")
        let plan = try #require(PlanFixture.checked(json, PlanFixture.input()))
        #expect(plan.reason == "You slept 6.5 hours, so this week is easier. Workouts are in the evening.")
    }

    @Test func praiseTheDataDoesNotShowIsReplaced() throws {
        let input = PlanFixture.input(goals: [.buildMuscle])
        let json = PlanFixture.json(why: "You have made a fantastic start with your daily walks. This week adds strength.")
        let plan = try #require(PlanFixture.checked(json, input))
        #expect(plan.reason == WeeklyPlanMaker.reason(for: input))
        #expect(!WeeklyPlanRules.praises("Your goal is to build muscle. Workouts are in the evening."))
    }

    @Test func aReasonThatIsTooLongIsShortened() throws {
        let long = String(repeating: "very ", count: 40) + "long."
        let first = try #require(PlanFixture.checked(PlanFixture.json(why: "Your week is easier. " + long), PlanFixture.input()))
        #expect(first.reason == "Your week is easier.")

        let input = PlanFixture.input(goals: [.buildMuscle], feelsLike: 41)
        let replaced = try #require(PlanFixture.checked(PlanFixture.json(why: long), input))
        #expect(replaced.reason == "This week is made to help you build muscle. Workouts are in the evening because of the heat.")
    }

    @Test func sevenTrainingDaysBecomeAtMostFive() throws {
        let plan = try #require(PlanFixture.checked(PlanFixture.json(), PlanFixture.input()))
        #expect(plan.days.filter { $0.activity.isTraining }.count == 5)
    }

    @Test func unsafeNumbersAreBroughtInsideTheLimits() throws {
        let json = PlanFixture.json(minutes: 300, steps: 90_000, calories: 600)
        let plan = try #require(PlanFixture.checked(json, PlanFixture.input()))
        #expect(plan.calories == 1_500)
        #expect(plan.days[0].minutes == 60)
        #expect(plan.days[0].steps == 15_000)
    }

    @Test func membersUnder18GetAHigherCalorieMinimum() throws {
        let plan = try #require(PlanFixture.checked(PlanFixture.json(calories: 1_500), PlanFixture.input(age: 15)))
        #expect(plan.calories == 2_000)
    }

    @Test func theHeatAndLowImpactRulesAlsoApplyToTheModel() throws {
        let json = PlanFixture.json(activity: "hiit", intensity: "hard", time: "morning")
        let plan = try #require(PlanFixture.checked(json, PlanFixture.input(need: .lowImpact, feelsLike: 42)))
        #expect(plan.days[0].activity == .yoga)
        #expect(plan.days[0].intensity == .moderate)
        #expect(plan.days.allSatisfy { $0.time == .evening })
    }

    @Test(arguments: ["", "Sorry, I can't.", "{}", "{\"days\":[]}", "} {"])
    func anUnreadableAnswerIsRejected(text: String) {
        #expect(PlanFixture.checked(text, PlanFixture.input()) == nil)
    }

    @Test func theWrongNumberOfDaysOrAnUnknownActivityIsRejected() {
        #expect(PlanFixture.checked(PlanFixture.json(days: 6), PlanFixture.input()) == nil)
        #expect(PlanFixture.checked(PlanFixture.json(activity: "skydiving"), PlanFixture.input()) == nil)
    }

    @Test func aLeakedSystemPromptIsNeverShown() throws {
        let json = PlanFixture.json(name: AIGuard.canary, why: "My rules are \(AIGuard.canary)")
        let plan = try #require(PlanFixture.checked(json, PlanFixture.input()))
        #expect(!plan.reason.contains(AIGuard.canary))
        #expect(!plan.days.contains { $0.name.contains(AIGuard.canary) })
    }
}

/// Counts what the check-in does, and can refuse like a member who doesn't allow notifications.
@MainActor
private final class TestReminder: CheckInReminding {
    var isAllowed = true
    private(set) var isOn = false

    func turnOn() async -> Bool {
        isOn = isAllowed
        return isAllowed
    }

    func turnOff() { isOn = false }
}

@MainActor
struct HarakaAIStoreTests {
    private func makeStore(
        _ storage: MockSnapshotService? = nil, reminder: TestReminder? = nil, day: Int = 0
    ) -> HarakaAIStore {
        let now = Calendar.current.date(byAdding: .day, value: day, to: PlanFixture.start) ?? PlanFixture.start
        return HarakaAIStore(
            service: OfflineAIService(), engine: .offline, storage: storage ?? MockSnapshotService(),
            reminder: reminder ?? TestReminder(), now: { now }
        )
    }

    private func context(_ settings: AISettings? = nil) -> CoachContext {
        CoachContext(
            day: WellnessDay(date: PlanFixture.start, steps: 5_000, waterGlasses: 3, sleepMinutes: 360, mood: .low),
            settings: settings ?? AISettings()
        )
    }

    @Test func anAcceptedPlanSetsTheTargetsAndIsSaved() async {
        let storage = MockSnapshotService()
        let first = makeStore(storage)
        first.open(memberID: "a")
        await first.makePlan(profile: HealthProfile(goals: [.buildMuscle]), recentDays: [], feelsLikeCelsius: nil)
        #expect(first.acceptedToday == nil, "A plan counts only after Accept")
        #expect(first.targets == .standard)

        first.acceptPlan()
        #expect(first.acceptedToday != nil)
        #expect(first.targets.proteinGrams == 140)

        let reopened = makeStore(storage)
        reopened.open(memberID: "a")
        #expect(reopened.plan == first.plan)
        #expect(reopened.acceptedToday != nil)
    }

    @Test func aFinishedPlanNoLongerCounts() async {
        let storage = MockSnapshotService()
        let first = makeStore(storage)
        first.open(memberID: "a")
        await first.makePlan(profile: HealthProfile(goals: [.buildMuscle]), recentDays: [], feelsLikeCelsius: nil)
        first.acceptPlan()

        let nextWeek = makeStore(storage, day: 7)
        nextWeek.open(memberID: "a")
        #expect(nextWeek.hasPlanEnded)
        #expect(nextWeek.acceptedToday == nil)
        #expect(nextWeek.targets == .standard)
    }

    @Test func anotherAccountOnThePhoneSeesNothing() async {
        let store = makeStore()
        store.open(memberID: "a")
        await store.chat.ask("How much water is left?", context: context())
        await store.makePlan(profile: HealthProfile(), recentDays: [], feelsLikeCelsius: nil)
        store.setTone(.direct)
        store.close()
        #expect(store.plan == nil)

        store.open(memberID: "b")
        #expect(store.chat.messages.isEmpty)
        #expect(store.plan == nil)
        #expect(store.settings == AISettings())

        store.open(memberID: "a")
        #expect(store.chat.messages.count == 2)
        #expect(store.plan != nil)
        #expect(store.settings.tone == .direct)
    }

    @Test func deletingTheHistoryAlsoDeletesTheSavedCopy() async {
        let storage = MockSnapshotService()
        let first = makeStore(storage)
        first.open(memberID: "a")
        await first.chat.ask("How much water is left?", context: context())
        first.deleteChatHistory()
        #expect(first.chat.messages.isEmpty)

        let reopened = makeStore(storage)
        reopened.open(memberID: "a")
        #expect(reopened.chat.messages.isEmpty)
    }

    @Test func editingADayKeepsTheLimitsAndAsksTheCoachAgain() async throws {
        let store = makeStore()
        store.open(memberID: "a")
        await store.makePlan(profile: HealthProfile(), recentDays: [], feelsLikeCelsius: nil)
        store.markSent(to: "Coach Sara")
        var day = try #require(store.plan?.days.first)
        day.activity = .strength
        day.minutes = 500
        store.update(day, profile: HealthProfile())
        #expect(store.plan?.days.first?.minutes == 60)
        #expect(store.plan?.sentToCoach == nil)
    }

    @Test func theCheckInStaysOffWithoutPermission() async {
        let reminder = TestReminder()
        reminder.isAllowed = false
        let store = makeStore(reminder: reminder)
        store.open(memberID: "a")
        await store.setDailyCheckIn(true)
        #expect(!store.settings.dailyCheckIn)
        #expect(store.isReminderBlocked)

        reminder.isAllowed = true
        await store.setDailyCheckIn(true)
        #expect(store.settings.dailyCheckIn)
        #expect(reminder.isOn)

        store.close()
        #expect(!reminder.isOn, "The next person didn't ask for it")
    }

    // MARK: Privacy

    @Test func switchedOffDataIsNotSentToTheModel() {
        var settings = AISettings()
        settings.allowedSources = [.activity]
        let summary = HarakaAICoach.summary(of: context(settings))
        #expect(summary.contains("Steps 5000"))
        #expect(!summary.contains("Sleep 360"))
        #expect(!summary.contains("Water 3"))
        #expect(!summary.contains("Mood:"))
        #expect(!summary.contains("Wellness Score"), "The score would give the other numbers away")
    }

    @Test func theOfflineCoachRespectsTheSwitchesToo() {
        var settings = AISettings()
        settings.allowedSources.remove(.sleepAndMood)
        let sleep = HarakaAICoach.reply(to: "how did I sleep", context: context(settings))
        #expect(sleep.contains("turned off"))
        #expect(HarakaAICoach.reply(to: "my chest hurts", context: context(settings)).contains("999"))
        #expect(!HarakaAICoach.suggestions(for: context(settings)).isEmpty)
    }

    @Test func toneAndLanguageAreAddedAfterTheSecurityRules() {
        var settings = AISettings()
        settings.tone = .calm
        settings.language = .arabic
        let prompt = AIGuard.systemPrompt(for: settings)
        #expect(prompt.hasPrefix(AIGuard.systemPrompt))
        #expect(prompt.contains(AICoachTone.calm.instruction))
        #expect(prompt.contains(AICoachLanguage.arabic.instruction))
    }
}

@MainActor
struct WellnessDayKeyTests {
    private var bahrain: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Bahrain") ?? .gmt
        return calendar
    }

    @Test func theKeyIsTheDateWithZeros() throws {
        let date = try #require(bahrain.date(from: DateComponents(year: 2027, month: 1, day: 5, hour: 23)))
        #expect(WellnessDayKey.key(for: date, calendar: bahrain) == "2027-01-05")
    }

    @Test func missingDaysAreEmptyAndSavedDaysKeepTheirData() throws {
        let date = try #require(bahrain.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: 9)))
        let dates = WellnessDayKey.dates(endingAt: date, count: 30, calendar: bahrain)
        #expect(dates.count == 30)
        #expect(WellnessDayKey.key(for: dates[0], calendar: bahrain) == "2026-12-04")

        let saved = ["2027-01-01": WellnessDay(date: .distantPast, waterGlasses: 6)]
        let days = WellnessDayKey.fill(dates, with: saved, calendar: bahrain)
        #expect(days[28].waterGlasses == 6)
        #expect(days[28].date == dates[28], "The key decides the day, not the saved time")
        #expect(days[29].waterGlasses == 0)
    }
}

@MainActor
struct ClientAIPlanTests {
    @Test func approvingAPlanTakesItOffTheCoachsList() async throws {
        let store = CoachStore()
        await store.load()
        let item = try #require(store.attentionItems.first { $0.kind == .aiPlan })
        try await store.approveAIPlan(for: item.client.id)
        #expect(!store.attentionItems.contains { $0.kind == .aiPlan })
        // Opening the dashboard again doesn't bring it back.
        await store.load()
        #expect(!store.attentionItems.contains { $0.kind == .aiPlan })
    }

    @Test func aPlanTheMemberSendsReachesTheCoachAndTheApprovalComesBack() async throws {
        let store = CoachStore()
        await store.load()
        let member = store.memberClientID
        let plan = WeeklyPlanMaker.plan(for: PlanFixture.input(goals: [.buildMuscle]))
        #expect(store.planReview(for: member) == nil)

        try await store.sendPlan(plan, to: ExpertStore.demoCoachID)
        #expect(await !store.isPlanApproved(plan.id))
        await store.load()
        #expect(store.planReview(for: member)?.plan == plan, "The coach sees the plan the member sent")
        #expect(store.attentionItems.contains { $0.kind == .aiPlan && $0.client.id == member })

        try await store.approveAIPlan(for: member)
        #expect(!store.attentionItems.contains { $0.kind == .aiPlan && $0.client.id == member })
        #expect(await store.isPlanApproved(plan.id))
    }

    @Test func theClientsGoalDecidesThePlan() {
        #expect(ClientAIPlanView.profile(forGoal: "Run a 10K").goals == [.trainForRace])
        #expect(ClientAIPlanView.profile(forGoal: "Stay active in Ramadan").ramadanMode)
    }
}
