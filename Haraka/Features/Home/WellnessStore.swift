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
        do {
            days = try await service.days(endingAt: now, count: ScoreRange.month.dayCount)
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

    // MARK: Quick Log

    /// Adds an entry to today and saves it. The entry can be undone until the next one.
    func log(_ entry: QuickLogEntry) async throws {
        let before = today
        let after = entry.applied(to: before)
        try await service.save(after)
        replaceToday(with: after)
        beforeLastLogged = before
        lastLogged = entry
    }

    /// Reverses the latest entry.
    func undoLastLog() async throws {
        guard let before = beforeLastLogged else { return }
        try await service.save(before)
        replaceToday(with: before)
        beforeLastLogged = nil
        lastLogged = nil
    }

    /// Hides the toast; the entry stays logged.
    func clearLastLogged() {
        lastLogged = nil
        beforeLastLogged = nil
    }

    private func replaceToday(with day: WellnessDay) {
        if let index = days.lastIndex(where: { calendar.isDate($0.date, inSameDayAs: day.date) }) {
            days[index] = day
        } else {
            days.append(day)
        }
    }
}
