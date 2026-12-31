import Foundation
import Observation

/// Shared wellness data for the member: the last 30 days, today's context and the latest
/// Quick Log entry. Created once in `HarakaApp` and injected with `.environment(_:)`, like
/// `WorkoutStore`, so Home, the Wellness Score screen and the Quick Log sheet stay in step.
@Observable
final class WellnessStore {
    /// Oldest first; the last day is today.
    private(set) var days: [WellnessDay] = []
    private(set) var context = WellnessContext(feelsLikeCelsius: nil, habits: nil, logAgain: [])
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false
    /// The latest Quick Log entry, until its toast is dismissed. Undo reverses it.
    private(set) var lastLogged: QuickLogEntry?

    /// The daily targets the scores use. An accepted AI Weekly Plan (Feature 2) changes the nutrition ones.
    private(set) var targets: WellnessTargets

    @ObservationIgnored private let service: any WellnessService
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored private let calendar: Calendar
    /// Today as it was before `lastLogged`, so Undo can put it back.
    @ObservationIgnored private var beforeLastLogged: WellnessDay?
    /// Whether the saved days have arrived. Until then `today` is only an empty stand-in.
    @ObservationIgnored private var hasLoadedDays = false
    /// The latest load, log or undo. The next one waits for it (see `inOrder`).
    @ObservationIgnored private var latestChange: Task<Void, any Error>?

    init(
        service: any WellnessService = MockWellnessService(),
        targets: WellnessTargets = .standard,
        now: @escaping () -> Date = { .now },
        calendar: Calendar = .current
    ) {
        self.service = service
        self.targets = targets
        self.clock = now
        self.calendar = calendar
    }

    var now: Date { clock() }

    /// Loads the last 30 days and Home's context. Safe to call again, e.g. to retry.
    func load() async {
        try? await inOrder { await self.loadDays() }
    }

    private func loadDays() async {
        do {
            days = try await service.days(endingAt: now, count: ScoreRange.month.dayCount)
            hasLoadedDays = true
            context = try await service.context(at: now)
            didFailToLoad = false
        } catch {
            didFailToLoad = true
        }
        hasLoaded = true
    }

    /// Asks for the weather again when Home opens, since it changes during the day.
    func refreshContext() async {
        guard let latest = try? await service.context(at: now) else { return }
        context = latest
    }

    /// Uses the accepted AI plan's targets, or the standard ones when there is no plan.
    func use(_ targets: WellnessTargets) {
        self.targets = targets
    }

    // MARK: Today

    /// Today as logged (empty if nothing is logged yet).
    var today: WellnessDay {
        if let last = days.last, calendar.isDate(last.date, inSameDayAs: now) {
            return last
        }
        return WellnessDay(date: calendar.startOfDay(for: now))
    }

    /// Today including the workouts the member saved today (Feature 4) and the foods in their
    /// Nutrition Diary (Feature 7).
    func today(including workouts: [CompletedWorkout], meals: [NutritionEntry]) -> WellnessDay {
        let day = WellnessMath.including(workouts, in: today, calendar: calendar)
        return WellnessMath.including(meals: meals, in: day, calendar: calendar)
    }

    func scores(for day: WellnessDay) -> PillarScores {
        WellnessMath.scores(for: day, targets: targets)
    }

    func tip(for day: WellnessDay) -> WellnessTip {
        WellnessMath.tip(for: day, targets: targets)
    }

    var dayPart: DayPart {
        WellnessMath.dayPart(at: now, calendar: calendar)
    }

    /// Whether to show the heat banner on Home.
    var isHot: Bool {
        (context.feelsLikeCelsius ?? 0) >= WellnessMath.heatWarningCelsius
    }

    // MARK: Trend

    /// The Wellness Score of each day in the range, oldest first. Today includes saved
    /// workouts, and every day includes the foods in the Nutrition Diary.
    func trend(
        _ range: ScoreRange, including workouts: [CompletedWorkout], meals: [NutritionEntry]
    ) -> [ScorePoint] {
        days.suffix(range.dayCount).map { day in
            let isToday = calendar.isDate(day.date, inSameDayAs: now)
            let active = isToday ? WellnessMath.including(workouts, in: day, calendar: calendar) : day
            let counted = WellnessMath.including(meals: meals, in: active, calendar: calendar)
            return ScorePoint(date: day.date, score: scores(for: counted).overall)
        }
    }

    /// One pillar's score of each day in the range, counted the same way as the Wellness Score.
    func trend(
        of pillar: Pillar, _ range: ScoreRange, including workouts: [CompletedWorkout], meals: [NutritionEntry]
    ) -> [ScorePoint] {
        days.suffix(range.dayCount).map { day in
            let isToday = calendar.isDate(day.date, inSameDayAs: now)
            let active = isToday ? WellnessMath.including(workouts, in: day, calendar: calendar) : day
            let counted = WellnessMath.including(meals: meals, in: active, calendar: calendar)
            return ScorePoint(date: day.date, score: scores(for: counted)[pillar])
        }
    }

    // MARK: Quick Log

    /// Adds an entry to today and saves it. The entry can be undone until the next one.
    /// Two quick taps both count: the second waits until the first is saved.
    func log(_ entry: QuickLogEntry) async throws {
        try await inOrder {
            // Saving replaces the whole day, so what is already saved has to be loaded first.
            if !self.hasLoadedDays { await self.loadDays() }
            guard self.hasLoadedDays else { throw WellnessStoreError.dayNotLoaded }

            let before = self.today
            let after = entry.applied(to: before)
            try await self.service.save(after)
            self.replaceToday(with: after)
            self.beforeLastLogged = before
            self.lastLogged = entry
        }
    }

    /// Reverses the latest entry.
    func undoLastLog() async throws {
        try await inOrder {
            guard let before = self.beforeLastLogged else { return }
            try await self.service.save(before)
            self.replaceToday(with: before)
            self.beforeLastLogged = nil
            self.lastLogged = nil
        }
    }

    /// Hides the toast; the entry stays logged.
    func clearLastLogged() {
        lastLogged = nil
        beforeLastLogged = nil
    }

    /// Runs loads and changes one at a time, in the order they were asked for. Each one starts from
    /// the day the one before it left, so none of them is lost.
    private func inOrder(_ change: @escaping () async throws -> Void) async throws {
        let previous = latestChange
        let task = Task {
            // If the one before failed, that was already reported to whoever asked for it.
            _ = await previous?.result
            try await change()
        }
        latestChange = task
        try await task.value
    }

    private func replaceToday(with day: WellnessDay) {
        if let index = days.lastIndex(where: { calendar.isDate($0.date, inSameDayAs: day.date) }) {
            days[index] = day
        } else {
            days.append(day)
        }
    }
}

/// Why an entry couldn't be logged.
enum WellnessStoreError: Error {
    /// Today's saved data couldn't be loaded, and logging without it would erase it.
    case dayNotLoaded
}
