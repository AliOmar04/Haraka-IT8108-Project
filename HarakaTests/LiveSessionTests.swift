import CoreLocation
import Foundation
import MapKit
import Testing
@testable import Haraka

// Unit tests for Feature 5, Screen 5.3 · Live Group Session: the calculations, the sample
// service and the store that runs a session.

// MARK: - Calculations

@MainActor
struct LiveSessionMathTests {

    private func person(_ name: String, _ km: Double) -> LiveParticipant {
        LiveParticipant(id: name.lowercased(), name: name, position: nil, distanceKm: km)
    }

    @Test func sessionOpensThirtyMinutesBeforeTheStartAndClosesFourHoursAfter() {
        let start = Date(timeIntervalSinceReferenceDate: 100_000)
        #expect(!LiveSessionMath.isOpen(startDate: start, now: start.addingTimeInterval(-31 * 60)))
        #expect(LiveSessionMath.isOpen(startDate: start, now: start.addingTimeInterval(-30 * 60)))
        #expect(LiveSessionMath.isOpen(startDate: start, now: start))
        #expect(LiveSessionMath.isOpen(startDate: start, now: start.addingTimeInterval(4 * 3600)))
        #expect(!LiveSessionMath.isOpen(startDate: start, now: start.addingTimeInterval(4 * 3600 + 1)))
    }

    @Test func leaderboardRanksTheFurthestFirst() {
        let rows = LiveSessionMath.leaderboard([person("Sara", 1.2), person("Ahmed", 2.6), person("Me", 2.4)], you: "me")
        #expect(rows.map(\.participant.name) == ["Ahmed", "Me", "Sara"])
        #expect(rows.map(\.rank) == [1, 2, 3])
        #expect(rows.map(\.isYou) == [false, true, false])
    }

    @Test func equalDistancesAreOrderedByNameSoTheListDoesNotJump() {
        let rows = LiveSessionMath.leaderboard([person("Zaid", 1), person("Amal", 1)], you: "nobody")
        #expect(rows.map(\.participant.name) == ["Amal", "Zaid"])
    }

    @Test func miniLeaderboardAddsYourRowWhenYouAreNotInTheTop() {
        let rows = LiveSessionMath.leaderboard(
            [person("A", 5), person("B", 4), person("C", 3), person("Me", 1)], you: "me"
        )
        let mini = LiveSessionMath.miniLeaderboard(rows, limit: 2)
        #expect(mini.map(\.participant.name) == ["A", "B", "Me"])
        #expect(mini.last?.rank == 4, "The member's real rank is kept")
    }

    @Test func miniLeaderboardDoesNotRepeatYouWhenYouAreInTheTop() {
        let rows = LiveSessionMath.leaderboard([person("A", 5), person("Me", 4), person("C", 3)], you: "me")
        let mini = LiveSessionMath.miniLeaderboard(rows, limit: 2)
        #expect(mini.map(\.participant.name) == ["A", "Me"])
    }

    @Test func paceIsSecondsPerKilometre() {
        // 2.4 km in 22:05 (1325 s) is 552 s/km, which the screen writes as 9'12".
        let pace = LiveSessionMath.paceSecondsPerKm(distanceKm: 2.4, elapsed: 1325)
        #expect(LiveSessionMath.paceText(pace) == "9'12\"")
    }

    @Test func paceAndSpeedWaitUntilThereIsEnoughDistanceToMeasure() {
        #expect(LiveSessionMath.paceSecondsPerKm(distanceKm: 0.01, elapsed: 60) == nil)
        #expect(LiveSessionMath.speedKmh(distanceKm: 0, elapsed: 60) == nil)
        #expect(LiveSessionMath.paceText(nil) == "–")
    }

    @Test func speedIsKilometresPerHour() throws {
        let speed = try #require(LiveSessionMath.speedKmh(distanceKm: 10, elapsed: 1800))
        #expect(abs(speed - 20) < 0.0001)
    }

    @Test func clockShowsMinutesAndSecondsThenHours() {
        #expect(LiveSessionMath.clockText(1325) == "22:05")
        #expect(LiveSessionMath.clockText(5) == "00:05")
        #expect(LiveSessionMath.clockText(3725) == "1:02:05")
        #expect(LiveSessionMath.clockText(-4) == "00:00")
    }

    @Test func pointOnRouteInterpolatesAndStopsAtTheFinish() throws {
        // Two legs along the equator, each about 111 km per degree of longitude.
        let route = [GeoPoint(latitude: 0, longitude: 0), GeoPoint(latitude: 0, longitude: 0.01), GeoPoint(latitude: 0, longitude: 0.02)]
        let length = LiveSessionMath.length(of: route)
        #expect(abs(length - 2_224) < 10)

        let middle = try #require(LiveSessionMath.point(onRoute: route, atMetres: length / 2))
        #expect(abs(middle.longitude - 0.01) < 0.0001)

        let beyond = try #require(LiveSessionMath.point(onRoute: route, atMetres: length * 3))
        #expect(beyond == route.last)
        #expect(LiveSessionMath.point(onRoute: [], atMetres: 10) == nil)
    }
}

// MARK: - The sample service

@MainActor
struct MockLiveSessionServiceTests {
    private let activity = SampleGroupActivities.activities(around: .now)[0]
    private let start = Date(timeIntervalSinceReferenceDate: 500_000)

    @Test func sampleMembersMoveFurtherAsTimePasses() {
        var clock = start
        let service = MockLiveSessionService(startedAt: start, now: { clock })
        let before = service.snapshot(of: activity)
        clock = start.addingTimeInterval(60)
        let after = service.snapshot(of: activity)

        #expect(before.count == 8)
        for (earlier, later) in zip(before, after) {
            #expect(later.distanceKm > earlier.distanceKm, "\(later.name) should have moved")
        }
    }

    @Test func aMemberStopsAtTheFinish() throws {
        let service = MockLiveSessionService(startedAt: start, now: { start.addingTimeInterval(100_000) })
        let routeKm = LiveSessionMath.length(of: activity.route) / 1000
        for member in service.snapshot(of: activity) {
            #expect(abs(member.distanceKm - routeKm) < 0.0001)
        }
    }

    @Test func theMemberAppearsOnceTheyShareAndLeavesWhenTheyStop() async throws {
        let service = MockLiveSessionService(startedAt: start, now: { start })
        let me = LiveParticipant(id: "me", name: "Naser", position: nil, distanceKm: 0.4)

        try await service.share(me, in: activity)
        #expect(service.snapshot(of: activity).contains(me))

        try await service.stopSharing(in: activity)
        #expect(!service.snapshot(of: activity).contains { $0.id == "me" })
    }

    @Test func sampleMessagesAreThereAtTheStartAndTheMemberCanAddTheirOwn() async throws {
        let clock = start
        let service = MockLiveSessionService(startedAt: start, now: { clock })
        #expect(service.currentMessages().map(\.authorName) == ["Ahmed", "Fatima"])

        let mine = LiveMessage(id: "1", authorID: "me", authorName: "Naser", text: "Hi", sentAt: clock)
        try await service.send(mine, in: activity)
        #expect(service.currentMessages().last == mine)
    }
}

// MARK: - The store

/// Positions the test hands over one by one, instead of GPS.
private struct NoPositions: PositionSource {
    func positions(for activity: GroupActivity) -> AsyncStream<PositionUpdate> {
        AsyncStream { $0.finish() }
    }
}

/// Positions from a stream the test controls.
private struct GivenPositions: PositionSource {
    let updates: AsyncStream<PositionUpdate>
    func positions(for activity: GroupActivity) -> AsyncStream<PositionUpdate> { updates }
}

/// The first message fails, the next ones arrive.
private final class FlakyLiveSessionService: LiveSessionService {
    let memberID = "me"
    private(set) var attempts: [LiveMessage] = []

    func participants(in activity: GroupActivity) -> AsyncStream<[LiveParticipant]> { AsyncStream { $0.finish() } }
    func messages(in activity: GroupActivity) -> AsyncStream<[LiveMessage]> { AsyncStream { $0.finish() } }
    func share(_ me: LiveParticipant, in activity: GroupActivity) async throws {}
    func stopSharing(in activity: GroupActivity) async throws {}
    func send(_ message: LiveMessage, in activity: GroupActivity) async throws {
        attempts.append(message)
        if attempts.count == 1 { throw DeadlineError() }
    }
}

/// A clock the test moves by hand.
private final class TestClock {
    var date: Date
    init(_ date: Date) { self.date = date }
    func advance(_ seconds: TimeInterval) { date = date.addingTimeInterval(seconds) }
}

@MainActor
struct LiveSessionStoreTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000)

    private func makeStore(
        type: ActivityType = .walk,
        isOffline: Bool = false,
        clock: TestClock
    ) -> (store: LiveSessionStore, service: MockLiveSessionService, activity: GroupActivity) {
        var activity = SampleGroupActivities.activities(around: start)[0]
        activity.type = type
        let service = MockLiveSessionService(startedAt: start, isOffline: isOffline, now: { clock.date })
        let store = LiveSessionStore(
            activity: activity, memberName: "Naser", service: service,
            positionSource: NoPositions(), now: { clock.date }
        )
        return (store, service, activity)
    }

    /// A point roughly this far north of the equator (the helper's degree length is approximate, so
    /// tests compare distances with a few metres of margin).
    private func point(metresNorth: Double) -> GeoPoint {
        GeoPoint(latitude: metresNorth / 111_195, longitude: 50)
    }

    @Test func distanceAddsUpAsThePhoneMoves() async {
        let clock = TestClock(start)
        let (store, _, _) = makeStore(clock: clock)

        await store.receive(point(metresNorth: 0))
        await store.receive(point(metresNorth: 100))
        await store.receive(point(metresNorth: 250))

        #expect(abs(store.distanceKm - 0.25) < 0.005)
    }

    @Test func tinyMovementsAreTreatedAsGPSNoise() async {
        let clock = TestClock(start)
        let (store, _, _) = makeStore(clock: clock)

        await store.receive(point(metresNorth: 0))
        await store.receive(point(metresNorth: 1))
        await store.receive(point(metresNorth: 2))

        #expect(store.distanceKm == 0)
    }

    @Test func positionsAreSharedWithTheGroup() async {
        let clock = TestClock(start)
        let (store, service, activity) = makeStore(clock: clock)

        await store.receive(point(metresNorth: 0))

        #expect(service.snapshot(of: activity).contains { $0.id == "me" && $0.name == "Naser" })
    }

    @Test func pausingStopsTrackingAndTakesTheMemberOffTheMap() async throws {
        let clock = TestClock(start)
        let (store, service, activity) = makeStore(clock: clock)
        await store.receive(point(metresNorth: 0))

        store.pause()
        #expect(store.phase == .paused)
        await store.receive(point(metresNorth: 500))
        #expect(store.distanceKm == 0, "Positions are ignored while paused")

        // The stop is sent in the background, so give it a moment.
        try await Task.sleep(for: .milliseconds(100))
        #expect(!service.snapshot(of: activity).contains { $0.id == "me" })
    }

    @Test func resumingCountsDistanceAgainButNotThePausedTime() async {
        let clock = TestClock(start)
        let (store, _, _) = makeStore(clock: clock)

        clock.advance(60)
        store.pause()
        clock.advance(300)
        #expect(store.elapsed(at: clock.date) == 60, "The clock stands still while paused")

        store.resume()
        #expect(store.phase == .live)
        clock.advance(30)
        #expect(store.elapsed(at: clock.date) == 90)
    }

    @Test func movingWhilePausedIsNotAddedAfterResuming() async {
        let (store, _, _) = makeStore(clock: TestClock(start))
        await store.receive(point(metresNorth: 0))
        await store.receive(point(metresNorth: 100))

        store.pause()
        await store.receive(point(metresNorth: 600))
        store.resume()
        await store.receive(point(metresNorth: 1_100))
        #expect(abs(store.distanceKm - 0.1) < 0.005, "The kilometre travelled while paused isn't counted")

        await store.receive(point(metresNorth: 1_150))
        #expect(abs(store.distanceKm - 0.15) < 0.005)
    }

    @Test func endingSavesTheTimeAndStopsTheSession() async {
        let clock = TestClock(start)
        let (store, _, _) = makeStore(clock: clock)

        clock.advance(1_200)
        let workout = await store.end()

        #expect(store.phase == .ended)
        #expect(workout.duration == 1_200)
        #expect(workout.kind == .walk)
        #expect(workout.distanceKm == 0)
        #expect(workout.calories > 0)
        #expect(workout.name.contains(store.activity.title))

        // The time stays at what it was, even later.
        clock.advance(500)
        #expect(store.elapsed(at: clock.date) == 1_200)
    }

    @Test func aYogaSessionIsSavedAsYoga() async {
        let clock = TestClock(start)
        let (store, _, _) = makeStore(type: .yoga, clock: clock)
        let workout = await store.end()
        #expect(workout.kind == .yoga)
        #expect(workout.distanceKm == nil)
    }

    @Test func aRunAndARideAreSavedAsWhatTheyAreWithTheirDistance() async throws {
        for (type, kind) in [(ActivityType.run, WorkoutKind.outdoorRun), (.cycle, .cycle)] {
            let (store, _, _) = makeStore(type: type, clock: TestClock(start))
            await store.receive(point(metresNorth: 0))
            await store.receive(point(metresNorth: 300))
            let workout = await store.end()
            #expect(workout.kind == kind)
            #expect(abs(try #require(workout.distanceKm) - 0.3) < 0.005)
        }
    }

    /// The first position can be far off, and a simulated location can change country.
    @Test func aJumpTheMemberCannotHaveMadeIsNotCounted() async {
        let (store, _, _) = makeStore(clock: TestClock(start))
        await store.receive(point(metresNorth: 0))
        await store.receive(point(metresNorth: 90_000))
        #expect(store.distanceKm == 0)

        await store.receive(point(metresNorth: 90_100))
        #expect(abs(store.distanceKm - 0.1) < 0.005, "Counting goes on from the new place")
    }

    @Test func turningLocationOffStopsShowingTheMemberOnTheMap() async throws {
        let clock = TestClock(start)
        var activity = SampleGroupActivities.activities(around: start)[0]
        activity.type = .walk
        let service = MockLiveSessionService(startedAt: start, now: { clock.date })
        let (updates, sender) = AsyncStream.makeStream(of: PositionUpdate.self)
        let store = LiveSessionStore(
            activity: activity, memberName: "Naser", service: service,
            positionSource: GivenPositions(updates: updates), now: { clock.date }
        )
        let running = Task { await store.run() }
        defer { running.cancel() }

        sender.yield(.position(point(metresNorth: 40)))
        try await waitUntil { service.snapshot(of: activity).contains { $0.id == "me" && $0.position != nil } }
        clock.advance(10)
        sender.yield(.denied)
        try await waitUntil { service.snapshot(of: activity).contains { $0.id == "me" && $0.position == nil } }

        #expect(service.snapshot(of: activity).contains { $0.id == "me" && $0.position == nil })
        #expect(store.position != nil, "Kept on this phone for an SOS")
    }

    @Test func runningTheSessionBringsInTheGroupAndRanksTheMember() async throws {
        let clock = TestClock(start)
        let (store, _, _) = makeStore(clock: clock)
        #expect(store.memberCount == 1, "Alone until the group arrives")

        let running = Task { await store.run() }
        try await waitUntil { store.memberCount == 9 && store.latestMessage != nil }
        running.cancel()

        #expect(store.memberCount == 9, "Eight sample members and the member")
        #expect(store.leaderboard.count == 9)
        #expect(store.leaderboard.last?.isYou == true, "The member hasn't moved yet")
        #expect(store.miniLeaderboard.map(\.rank) == [1, 2, 9])
        #expect(store.latestMessage?.authorName == "Fatima")
        #expect(store.others.count == 8)
    }

    @Test func anSOSCarriesTheMembersLocation() async throws {
        let clock = TestClock(start)
        let (store, service, _) = makeStore(clock: clock)
        await store.receive(point(metresNorth: 40))

        await store.sendSOS()

        #expect(store.sosResult == .sentWithLocation)
        let sos = try #require(service.currentMessages().last)
        #expect(sos.kind == .sos)
        #expect(sos.authorID == "me")
        #expect(sos.location != nil)

        store.dismissSOSResult()
        #expect(store.sosResult == nil)
    }

    @Test func anSOSWithLocationOffSaysTheGroupDoesNotKnowWhere() async throws {
        let (store, service, _) = makeStore(clock: TestClock(start))
        store.handle(.denied)
        #expect(store.isLocationOff)

        await store.sendSOS()

        #expect(store.sosResult == .sentWithoutLocation)
        let sos = try #require(service.currentMessages().last)
        #expect(sos.kind == .sos)
        #expect(sos.location == nil)
        #expect(sos.text.contains("Location unknown"))
    }

    @Test func theLocationIsAddedToAnSOSSentBeforeThePhoneKnewIt() async throws {
        let (store, service, _) = makeStore(clock: TestClock(start))
        await store.sendSOS()
        #expect(store.sosResult == .sentWithoutLocation)
        let first = try #require(service.currentMessages().last)

        await store.receive(point(metresNorth: 40))

        #expect(store.sosResult == .sentWithLocation, "The open alert now says so")
        let sos = service.currentMessages().filter { $0.kind == .sos }
        #expect(sos.count == 1, "The group must not get two SOS")
        #expect(sos.first?.id == first.id)
        #expect(sos.first?.location == store.position)
        #expect(sos.first?.text.contains("Location unknown") == false)
    }

    @Test func addingTheLocationLaterDoesNotBringTheAlertBack() async {
        let (store, service, _) = makeStore(clock: TestClock(start))
        await store.sendSOS()
        store.dismissSOSResult()

        await store.receive(point(metresNorth: 40))

        #expect(store.sosResult == nil)
        #expect(service.currentMessages().last?.location != nil)
    }

    @Test func tryingAFailedSOSAgainOnceTheLocationIsKnownIsStillOneSOS() async {
        let service = FlakyLiveSessionService()
        let store = LiveSessionStore(
            activity: SampleGroupActivities.activities(around: start)[0], memberName: "Naser",
            service: service, positionSource: NoPositions()
        )
        await store.sendSOS()
        #expect(store.sosResult == .failed)
        await store.receive(point(metresNorth: 40))
        await store.sendSOS()

        #expect(store.sosResult == .sentWithLocation)
        #expect(service.attempts.count == 2)
        #expect(Set(service.attempts.map(\.id)).count == 1, "The group must not get two SOS")
        #expect(service.attempts.last?.location != nil)
    }

    @Test func anSOSAfterLocationWasTurnedOffSendsTheLastPlaceKnown() async {
        let (store, _, _) = makeStore(clock: TestClock(start))
        await store.receive(point(metresNorth: 40))
        store.handle(.denied)

        await store.sendSOS()
        #expect(store.sosResult == .sentWithLastLocation)

        // Turned on again: back to normal.
        store.handle(.position(point(metresNorth: 60)))
        await store.sendSOS()
        #expect(store.sosResult == .sentWithLocation)
    }

    @Test func anSOSThatDoesNotReachTheGroupIsNeverShownAsSent() async {
        let (store, service, _) = makeStore(isOffline: true, clock: TestClock(start))
        await store.receive(point(metresNorth: 40))

        await store.sendSOS()

        #expect(store.sosResult == .failed)
        #expect(store.isOffline)
        #expect(!service.currentMessages().contains { $0.kind == .sos })
    }

    @Test func aFailedChatMessageIsReported() async {
        let (store, _, _) = makeStore(isOffline: true, clock: TestClock(start))
        #expect(await store.send("Hi") == false)
        #expect(store.isOffline)
    }

    @Test func aSuspendedMemberCannotChatButCanSendAnSOS() async {
        let service = MockLiveSessionService(startedAt: start, isSuspended: true)
        let store = LiveSessionStore(
            activity: SampleGroupActivities.activities(around: start)[0], memberName: "Naser",
            service: service, positionSource: NoPositions()
        )
        #expect(await store.send("Hi") == false)
        #expect(store.isSuspended)
        #expect(!store.isOffline, "The connection is fine, so the screen must not blame it")

        await store.sendSOS()
        #expect(store.sosResult == .sentWithoutLocation)
        #expect(service.currentMessages().last?.kind == .sos)
    }

    @Test func sendingAFailedMessageAgainKeepsItsID() async {
        let service = FlakyLiveSessionService()
        let store = LiveSessionStore(
            activity: SampleGroupActivities.activities(around: start)[0], memberName: "Naser",
            service: service, positionSource: NoPositions()
        )
        await store.sendSOS()
        #expect(store.sosResult == .failed)
        await store.sendSOS()
        #expect(store.sosResult == .sentWithoutLocation)
        #expect(!store.isOffline)
        #expect(service.attempts.count == 2)
        #expect(Set(service.attempts.map(\.id)).count == 1, "The group must not get two SOS")
    }

    @Test func distanceKeepsCountingWithNoInternet() async {
        let (store, _, _) = makeStore(isOffline: true, clock: TestClock(start))
        await store.receive(point(metresNorth: 0))
        await store.receive(point(metresNorth: 100))
        #expect(store.isOffline)
        #expect(abs(store.distanceKm - 0.1) < 0.005)
    }

    @Test func anotherMembersSOSIsPinnedOnTheMapButNotYourOwn() async throws {
        let (store, service, activity) = makeStore(clock: TestClock(start))
        let sara = LiveMessage(id: "1", authorID: "sara", authorName: "Sara", text: "Sara needs help",
                               sentAt: start, kind: .sos, location: point(metresNorth: 10))
        try await service.send(sara, in: activity)
        await store.receive(point(metresNorth: 0))
        await store.sendSOS()

        let running = Task { await store.run() }
        try await waitUntil { !store.sosAlerts.isEmpty }
        running.cancel()

        #expect(store.sosAlerts.map(\.authorID) == ["sara"])
    }

    @Test func theRouteMapLeavesRoomAroundThePins() {
        let route = SampleGroupActivities.activities(around: start)[0].route
        let region = LiveSessionMath.region(fitting: route)
        let longitudes = route.map(\.longitude)
        let width = (longitudes.max() ?? 0) - (longitudes.min() ?? 0)
        #expect(region.span.longitudeDelta > width * 1.5)
    }

    @Test func emptyMessagesAreNotSent() async {
        let clock = TestClock(start)
        let (store, service, _) = makeStore(clock: clock)

        await store.send("   ")
        await store.send(" On my way ")

        let mine = service.currentMessages().filter { $0.authorID == "me" }
        #expect(mine.map(\.text) == ["On my way"])
    }
}

// MARK: - Opening a session from Activity Details

@MainActor
struct LiveSessionAccessTests {

    @Test func theSessionOpensOnlyForAJoinedActivityWithARouteNearItsStart() async throws {
        let now = Date.now
        let store = GroupActivityStore(service: MockGroupActivityService(now: now))
        await store.load()
        let walk = try #require(store.activity(id: "sunset-walk-bahrain-bay"))

        #expect(!store.canOpenLiveSession(walk, now: now), "Not joined yet")

        try await store.join(walk)
        let joined = try #require(store.activity(id: walk.id))
        #expect(store.canOpenLiveSession(joined, now: now), "Joined, and it starts in 20 minutes")
        #expect(!store.canOpenLiveSession(joined, now: now.addingTimeInterval(-3 * 3600)), "Too early")
        #expect(!store.canOpenLiveSession(joined, now: now.addingTimeInterval(5 * 3600)), "Over")
    }

    @Test func anActivityWithoutARouteHasNoLiveSession() async throws {
        let now = Date.now
        let store = GroupActivityStore(service: MockGroupActivityService(now: now))
        await store.load()
        var yoga = try #require(store.activity(id: "sunrise-yoga-arad-fort"))
        try await store.join(yoga)
        yoga = try #require(store.activity(id: yoga.id))
        yoga.startDate = now

        #expect(yoga.route.isEmpty)
        #expect(!store.canOpenLiveSession(yoga, now: now))
    }
}

/// Waits until `condition` is true, for up to 5 seconds, so a busy Mac doesn't fail the test.
@MainActor
private func waitUntil(_ condition: () -> Bool) async throws {
    for _ in 0..<100 where !condition() {
        try await Task.sleep(for: .milliseconds(50))
    }
}
