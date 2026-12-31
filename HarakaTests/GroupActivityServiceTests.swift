import Foundation
import Testing
@testable import Haraka

// Unit tests for the logic behind the Firestore group activities: the spot rules, the dated
// sample ids, the per-device member id, the timeout, and the store's safety checks. (Firestore
// itself is not called; these cover the parts that decide what gets written.)

@MainActor
struct ActivitySpotsTests {

    @Test func joiningTakesOneSpot() throws {
        #expect(try ActivitySpots.afterJoining(count: 12, capacity: 20, alreadyJoined: false) == 13)
    }

    @Test func takingTheLastSpotWorks() throws {
        #expect(try ActivitySpots.afterJoining(count: 19, capacity: 20, alreadyJoined: false) == 20)
    }

    @Test func joiningAFullActivityThrows() {
        #expect(throws: GroupActivityError.full) {
            try ActivitySpots.afterJoining(count: 20, capacity: 20, alreadyJoined: false)
        }
    }

    @Test func joiningTwiceChangesNothingEvenWhenFull() throws {
        #expect(try ActivitySpots.afterJoining(count: 20, capacity: 20, alreadyJoined: true) == 20)
    }

    @Test func leavingGivesTheSpotBack() {
        #expect(ActivitySpots.afterLeaving(count: 13, wasJoined: true) == 12)
    }

    @Test func leavingWithoutHavingJoinedChangesNothing() {
        #expect(ActivitySpots.afterLeaving(count: 13, wasJoined: false) == 13)
    }

    @Test func theCountNeverGoesBelowZero() {
        #expect(ActivitySpots.afterLeaving(count: 0, wasJoined: true) == 0)
    }
}

@MainActor
struct SeededActivitiesTests {

    @Test func idsAreUniqueAndHaveTheDate() {
        let day = DateComponents(calendar: .current, year: 2026, month: 12, day: 2, hour: 9).date!
        let seeded = SampleGroupActivities.seeded(on: day)

        #expect(Set(seeded.map(\.id)).count == seeded.count)
        #expect(seeded.allSatisfy { $0.id.contains("-20261202") })
    }

    @Test func laterTheSameDayOnlyTheActivityStartingSoonIsNew() {
        let morning = DateComponents(calendar: .current, year: 2026, month: 12, day: 2, hour: 8).date!
        let evening = DateComponents(calendar: .current, year: 2026, month: 12, day: 2, hour: 17).date!
        let morningIDs = Set(SampleGroupActivities.seeded(on: morning).map(\.id))

        let new = SampleGroupActivities.seeded(on: evening).filter { !morningIDs.contains($0.id) }

        #expect(new.map(\.title) == ["Waterfront Walk"])
    }

    @Test func moreAreAddedWhenNoLiveSessionIsOpen() {
        let morning = DateComponents(calendar: .current, year: 2026, month: 12, day: 2, hour: 8).date!
        let seeded = SampleGroupActivities.seeded(on: morning)
        #expect(!SampleGroupActivities.needsMore(seeded, now: morning))

        // Four are left at 17:00, but the walk and the run of the morning are over.
        let evening = morning.addingTimeInterval(9 * 3600)
        let left = seeded.filter { $0.startDate > evening }
        #expect(left.count == 4)
        #expect(SampleGroupActivities.needsMore(left, now: evening))
        #expect(!SampleGroupActivities.needsMore(left + SampleGroupActivities.seeded(on: evening), now: evening))
    }

    @Test func moreAreAddedWhenFewerThanThreeAreLeft() {
        let now = Date.now
        #expect(SampleGroupActivities.needsMore(Array(SampleGroupActivities.seeded(on: now).prefix(2)), now: now))
    }

    @Test func aNewDayGivesNewIDsSoOldJoinsAreNotOverwritten() {
        let first = DateComponents(calendar: .current, year: 2026, month: 12, day: 2, hour: 9).date!
        let second = DateComponents(calendar: .current, year: 2026, month: 12, day: 3, hour: 9).date!

        let firstIDs = Set(SampleGroupActivities.seeded(on: first).map(\.id))
        let secondIDs = Set(SampleGroupActivities.seeded(on: second).map(\.id))

        #expect(firstIDs.isDisjoint(with: secondIDs))
    }

    @Test func seededActivitiesKeepTheSampleDetails() {
        let now = Date.now
        let plain = SampleGroupActivities.activities(around: now)
        let seeded = SampleGroupActivities.seeded(on: now)

        #expect(seeded.map(\.title) == plain.map(\.title))
        #expect(seeded.map(\.participantCount) == plain.map(\.participantCount))
    }
}

@MainActor
struct DeviceMemberIDTests {

    /// A throw-away `UserDefaults`, so the tests never touch the app's real settings.
    private func makeDefaults() -> UserDefaults {
        let name = "DeviceMemberIDTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func theSamePhoneKeepsTheSameID() {
        let defaults = makeDefaults()
        #expect(DeviceMemberID.current(defaults: defaults) == DeviceMemberID.current(defaults: defaults))
    }

    @Test func differentPhonesGetDifferentIDs() {
        #expect(DeviceMemberID.current(defaults: makeDefaults()) != DeviceMemberID.current(defaults: makeDefaults()))
    }
}

@MainActor
struct DeadlineTests {
    private struct Boom: Error {}

    @Test func aFastOperationReturnsItsResult() async throws {
        let value = try await withDeadline(.seconds(5)) { 42 }
        #expect(value == 42)
    }

    @Test func aSlowOperationTimesOut() async {
        await #expect(throws: DeadlineError.self) {
            try await withDeadline(.milliseconds(50)) {
                try await Task.sleep(for: .seconds(30))
                return 1
            }
        }
    }

    @Test func theOperationsOwnErrorIsPassedOn() async {
        await #expect(throws: Boom.self) {
            try await withDeadline(.seconds(5)) { () async throws -> Int in throw Boom() }
        }
    }
}

@MainActor
struct GroupActivityStoreSafetyTests {

    /// Loads activities fine, but fails to load which ones are joined.
    private struct HalfBrokenService: GroupActivityService {
        struct LoadError: Error {}
        func activities() async throws -> [GroupActivity] { SampleGroupActivities.activities(around: .now) }
        func joinedActivityIDs() async throws -> Set<GroupActivity.ID> { throw LoadError() }
        func join(_ activityID: GroupActivity.ID) async throws -> GroupActivity { throw LoadError() }
        func leave(_ activityID: GroupActivity.ID) async throws -> GroupActivity { throw LoadError() }
    }

    /// Counts joins and takes a moment, so two taps can overlap.
    private final class SlowService: GroupActivityService {
        var joinCalls = 0
        let activity = SampleGroupActivities.activities(around: .now)[0]

        func activities() async throws -> [GroupActivity] { [activity] }
        func joinedActivityIDs() async throws -> Set<GroupActivity.ID> { [] }
        func join(_ activityID: GroupActivity.ID) async throws -> GroupActivity {
            joinCalls += 1
            try await Task.sleep(for: .milliseconds(100))
            return activity
        }
        func leave(_ activityID: GroupActivity.ID) async throws -> GroupActivity { activity }
    }

    @Test func aFailedLoadKeepsNoHalfData() async {
        let store = GroupActivityStore(service: HalfBrokenService())

        await store.load()

        #expect(store.didFailToLoad)
        #expect(store.activities.isEmpty)
    }

    @Test func aDoubleTapOnJoinSendsOneRequest() async throws {
        let service = SlowService()
        let store = GroupActivityStore(service: service)
        await store.load()

        async let first: Void = store.join(service.activity)
        async let second: Void = store.join(service.activity)
        _ = try await (first, second)

        #expect(service.joinCalls == 1)
        #expect(store.isJoined(service.activity))
    }
}
