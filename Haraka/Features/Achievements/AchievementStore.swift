import Foundation
import Observation

/// The member's XP, level and badges (Screens 9.1 and 9.2). Created once in `HarakaApp` and
/// injected with `.environment(_:)`. `ProgressTracking` gives it the latest activity.
@Observable
final class AchievementStore {
    private(set) var stats = ActivityStats()
    /// Earned badges and when they were earned.
    private(set) var earned: [Badge: Date] = [:]
    /// Badges just earned and not celebrated yet. The first one is on screen (Screen 9.2).
    private(set) var celebrations: [Badge] = []
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false

    @ObservationIgnored private let service: any AchievementService
    @ObservationIgnored private let clock: () -> Date

    init(service: any AchievementService = MockAchievementService(), now: @escaping () -> Date = { .now }) {
        self.service = service
        self.clock = now
    }

    var xp: Int { XPMath.xp(for: stats, badges: earned.keys) }
    var level: Int { XPMath.level(for: xp) }

    func progress(of badge: Badge) -> Int {
        earned[badge] != nil ? badge.target : badge.progress(stats, level: level)
    }

    /// The locked badge the member is closest to.
    var nextBadge: Badge? {
        Badge.allCases
            .filter { earned[$0] == nil }
            .max { share(of: $0) < share(of: $1) }
    }

    private func share(of badge: Badge) -> Double {
        Double(progress(of: badge)) / Double(badge.target)
    }

    func load() async {
        do {
            earned = try await service.earnedBadges()
            hasLoaded = true
            didFailToLoad = false
        } catch {
            didFailToLoad = true
        }
        await unlockAndSave()
    }

    /// Takes the latest activity and unlocks every badge it reaches.
    func update(with stats: ActivityStats) async {
        self.stats = stats
        await unlockAndSave()
    }

    private func unlockAndSave() async {
        guard unlockReached() else { return }
        // If saving fails, the badge is worked out again from the same activity next time.
        try? await service.save(earned)
    }

    /// The celebration was closed: shows the next one, if several were earned together.
    func finishCelebration() {
        if !celebrations.isEmpty { celebrations.removeFirst() }
    }

    /// Nothing is unlocked before the earned badges are known, so an old badge is never celebrated twice.
    private func unlockReached() -> Bool {
        guard hasLoaded else { return false }
        var didUnlock = false
        // Again after each badge: its XP may be what completes the Level 10 badge.
        while let badge = Badge.allCases.first(where: {
            earned[$0] == nil && $0.progress(stats, level: level) >= $0.target
        }) {
            earned[badge] = clock()
            celebrations.append(badge)
            didUnlock = true
        }
        return didUnlock
    }
}
