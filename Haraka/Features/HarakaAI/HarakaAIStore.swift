import Foundation
import Observation

/// Everything Haraka AI keeps for the signed-in member (Feature 2): the chat, the weekly plan and
/// the settings. Created once in `HarakaApp` and injected with `.environment(_:)`, so Home, Train,
/// the chat and the settings show the same plan and choices.
///
/// Saved on the phone, separately for each account. `open(memberID:)` loads an account's data after
/// sign-in and `close()` takes it off the screen after sign-out.
@Observable
final class HarakaAIStore {
    /// The conversation on Screen 2.1.
    let chat: AICoachStore
    private(set) var settings = AISettings()
    private(set) var plan: WeeklyPlan?
    private(set) var isMakingPlan = false
    /// The check-in was turned on but notifications are off for Haraka in the phone's Settings.
    private(set) var isReminderBlocked = false

    @ObservationIgnored private let service: any HarakaAIService
    @ObservationIgnored private let storage: any HarakaSnapshotService
    @ObservationIgnored private let reminder: any CheckInReminding
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored private var memberID: String?
    @ObservationIgnored private var variation = 0

    /// How many messages are kept on the phone.
    static let savedMessageLimit = 60

    init(
        service: any HarakaAIService, engine: AIReplySource,
        storage: any HarakaSnapshotService = MockSnapshotService(),
        reminder: any CheckInReminding = NoCheckInReminder(),
        now: @escaping () -> Date = { .now }
    ) {
        self.service = service
        self.storage = storage
        self.reminder = reminder
        self.clock = now
        self.chat = AICoachStore(service: service, engine: engine)
        chat.onChange = { [weak self] messages in self?.save(messages) }
    }

    /// The offline coach with nothing saved, for previews, tests and sample-data runs.
    convenience init() {
        self.init(service: OfflineAIService(), engine: .offline)
    }

    var now: Date { clock() }

    // MARK: Accounts

    func open(memberID: String) {
        self.memberID = memberID
        settings = storage.load(AISettings.self, key: key("settings")) ?? AISettings()
        plan = storage.load(WeeklyPlan.self, key: key("plan"))
        chat.open(storage.load([AIChatMessage].self, key: key("chat")) ?? [])
        variation = 0
        isMakingPlan = false
        isReminderBlocked = false
        if settings.dailyCheckIn {
            Task { _ = await reminder.turnOn() }
        }
    }

    func close() {
        memberID = nil
        settings = AISettings()
        plan = nil
        isMakingPlan = false
        isReminderBlocked = false
        chat.open([])
        // The next person on this phone didn't ask for it.
        reminder.turnOff()
    }

    // MARK: Settings (Screen 2.3)

    func setAllowed(_ isAllowed: Bool, _ source: AIDataSource) {
        if isAllowed {
            settings.allowedSources.insert(source)
        } else {
            settings.allowedSources.remove(source)
            chat.forgetEarlierMessages()
        }
        saveSettings()
    }

    func setTone(_ tone: AICoachTone) {
        settings.tone = tone
        saveSettings()
    }

    func setLanguage(_ language: AICoachLanguage) {
        settings.language = language
        saveSettings()
    }

    /// Turns the evening check-in on or off. It stays off when the member doesn't allow notifications.
    func setDailyCheckIn(_ isOn: Bool) async {
        settings.dailyCheckIn = isOn
        isReminderBlocked = false
        if isOn {
            let member = memberID
            let isScheduled = await reminder.turnOn()
            // Signed out while the permission question was open.
            guard member == memberID else { return reminder.turnOff() }
            if !isScheduled {
                settings.dailyCheckIn = false
                isReminderBlocked = true
            }
        } else {
            reminder.turnOff()
        }
        saveSettings()
    }

    /// Erases the conversation from the screen and the phone. Workouts, meals and the plan stay.
    func deleteChatHistory() {
        chat.open([])
        save([])
    }

    // MARK: Weekly plan (Screen 2.2)

    /// The plan's day for today, once the member has accepted the plan.
    var acceptedToday: PlanDay? {
        guard let plan, plan.isAccepted else { return nil }
        return plan.day(on: now)
    }

    /// Today's targets with the accepted plan's nutrition, or the standard ones.
    var targets: WellnessTargets {
        var targets = WellnessTargets.standard
        if let plan, acceptedToday != nil {
            targets.calories = plan.calories
            targets.proteinGrams = plan.proteinGrams
            targets.waterGlasses = plan.waterGlasses
        }
        return targets
    }

    /// The plan's seven days are over.
    var hasPlanEnded: Bool {
        guard let last = plan?.days.last else { return false }
        return last.date < Calendar.current.startOfDay(for: now)
    }

    /// Makes a new plan. It replaces the old one, and counts only after the member accepts it.
    func makePlan(profile: HealthProfile, recentDays: [WellnessDay], feelsLikeCelsius: Double?) async {
        guard !isMakingPlan else { return }
        isMakingPlan = true
        let member = memberID
        if plan != nil { variation += 1 }
        let input = WeeklyPlanMaker.input(
            startDate: now, profile: profile, recentDays: recentDays, targets: .standard,
            feelsLikeCelsius: feelsLikeCelsius, settings: settings, variation: variation
        )
        let new = await service.weeklyPlan(for: input)
        // Signed out, or switched account, while the model was answering.
        guard member == memberID else { return }
        plan = new
        isMakingPlan = false
        savePlan()
    }

    func acceptPlan() {
        plan?.isAccepted = true
        savePlan()
    }

    /// Saves the member's change to one day, inside the same limits as the model's plans.
    func update(_ day: PlanDay, profile: HealthProfile) {
        guard let index = plan?.days.firstIndex(where: { $0.id == day.id }) else { return }
        plan?.days[index] = WeeklyPlanRules.safe(day, input: WeeklyPlanInput(startDate: now, profile: profile))
        // The coach has the old version.
        plan?.sentToCoach = nil
        savePlan()
    }

    func markSent(to coachName: String) {
        plan?.sentToCoach = coachName
        savePlan()
    }

    // MARK: Saving

    private func key(_ name: String) -> String { "haraka.ai.\(memberID ?? "").\(name)" }

    private func saveSettings() {
        guard memberID != nil else { return }
        storage.save(settings, key: key("settings"))
    }

    private func savePlan() {
        guard memberID != nil, let plan else { return }
        storage.save(plan, key: key("plan"))
    }

    private func save(_ messages: [AIChatMessage]) {
        guard memberID != nil else { return }
        storage.save(Array(messages.suffix(Self.savedMessageLimit)), key: key("chat"))
    }
}
