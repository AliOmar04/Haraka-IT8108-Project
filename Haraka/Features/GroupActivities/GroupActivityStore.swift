import Foundation
import Observation

/// Shared group activity data: the upcoming activities and which ones the member has joined.
/// Created once in `HarakaApp` and injected with `.environment(_:)`, like `WorkoutStore`, so the
/// map, the details screen and (later) the Live Group Session all see the same joins.
@Observable
final class GroupActivityStore {
    /// Upcoming activities, soonest first.
    private(set) var activities: [GroupActivity] = []
    /// Activities the member has joined.
    private(set) var joinedIDs: Set<GroupActivity.ID> = []
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false

    /// Activities with a join or leave in progress, so a double tap can't send it twice.
    @ObservationIgnored private var changing: Set<GroupActivity.ID> = []
    @ObservationIgnored private let service: any GroupActivityService
    @ObservationIgnored private let liveService: any LiveSessionService
    @ObservationIgnored private let positionSource: any PositionSource

    /// - Parameters:
    ///   - service: loads, joins and leaves activities.
    ///   - liveService: shares positions and messages during a live session (Screen 5.3).
    ///   - positionSource: where the member's own positions come from during a live session.
    ///     The sample default walks the route; the real app passes `GPSPositionSource()`.
    init(
        service: any GroupActivityService = MockGroupActivityService(),
        liveService: any LiveSessionService = MockLiveSessionService(),
        positionSource: any PositionSource = SimulatedPositionSource.sample
    ) {
        self.service = service
        self.liveService = liveService
        self.positionSource = positionSource
    }

    func load() async {
        do {
            // Both are loaded before either is kept, so a failure never leaves half the data.
            let loadedActivities = try await service.activities()
            let loadedJoinedIDs = try await service.joinedActivityIDs()
            activities = loadedActivities
            joinedIDs = loadedJoinedIDs
            didFailToLoad = false
        } catch {
            didFailToLoad = true
        }
        hasLoaded = true
    }

    /// Forgets the member's joins when they sign out, so the next account doesn't see them.
    func reset() {
        activities = []
        joinedIDs = []
        hasLoaded = false
    }

    func activities(matching filter: ActivityFilter) -> [GroupActivity] {
        activities.filter(filter.matches)
    }

    func activity(id: GroupActivity.ID) -> GroupActivity? {
        activities.first { $0.id == id }
    }

    func isJoined(_ activity: GroupActivity) -> Bool {
        joinedIDs.contains(activity.id)
    }

    /// Reserves a spot. Throws `GroupActivityError.full` if there are no spots left.
    func join(_ activity: GroupActivity) async throws {
        guard !isJoined(activity), changing.insert(activity.id).inserted else { return }
        defer { changing.remove(activity.id) }
        let updated = try await service.join(activity.id)
        replace(updated)
        joinedIDs.insert(activity.id)
    }

    /// Gives the spot back.
    func leave(_ activity: GroupActivity) async throws {
        guard isJoined(activity), changing.insert(activity.id).inserted else { return }
        defer { changing.remove(activity.id) }
        let updated = try await service.leave(activity.id)
        replace(updated)
        joinedIDs.remove(activity.id)
    }

    /// Starts a live session for an activity the member has joined (Screen 5.3).
    func makeLiveSession(for activity: GroupActivity, memberName: String) -> LiveSessionStore {
        LiveSessionStore(activity: activity, memberName: memberName, service: liveService, positionSource: positionSource)
    }

    /// `true` when the member can open the live session: they joined, the activity has a route
    /// to follow, and it is close to its start time (or running).
    func canOpenLiveSession(_ activity: GroupActivity, now: Date = .now) -> Bool {
        isJoined(activity) && activity.route.count > 1
            && LiveSessionMath.isOpen(startDate: activity.startDate, now: now)
    }

    private func replace(_ activity: GroupActivity) {
        if let index = activities.firstIndex(where: { $0.id == activity.id }) {
            activities[index] = activity
        }
    }
}
