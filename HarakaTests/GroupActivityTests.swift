import CoreLocation
import Foundation
import MapKit
import Testing
@testable import Haraka

// Unit tests for Feature 5 · Live Group Activities: filters, joining and leaving, and formats.

@MainActor
struct GroupActivityFilterTests {
    private let activities = SampleGroupActivities.activities(around: Date(timeIntervalSinceReferenceDate: 0))

    @Test func allShowsEverything() {
        #expect(activities.filter(ActivityFilter.all.matches).count == activities.count)
    }

    @Test(arguments: ActivityType.allCases)
    func typeFilterShowsOnlyThatType(_ type: ActivityType) {
        let shown = activities.filter(ActivityFilter.type(type).matches)
        #expect(!shown.isEmpty, "Sample data should have at least one \(type) activity")
        #expect(shown.allSatisfy { $0.type == type })
    }

    @Test func womenOnlyShowsOnlyWomenOnlyGroups() {
        let shown = activities.filter(ActivityFilter.womenOnly.matches)
        #expect(shown.map(\.id).sorted() == ["ladies-walk-arad-bay", "sunrise-yoga-arad-fort"])
    }

    @Test func filterChipsAreAllTypesPlusAllAndWomenOnly() {
        #expect(ActivityFilter.allCases.count == ActivityType.allCases.count + 2)
        #expect(ActivityFilter.allCases.first == .all)
        #expect(ActivityFilter.allCases.last == .womenOnly)
    }

    @Test func theMapShowsEveryMatchingActivityWithoutZoomingInTooFar() {
        for filter in ActivityFilter.allCases {
            let shown = activities.filter(filter.matches)
            let region = NearbyActivitiesView.region(showing: shown)

            #expect(region.span.latitudeDelta >= 0.04)
            #expect(region.span.longitudeDelta >= 0.04)
            #expect(shown.allSatisfy {
                abs($0.location.latitude - region.center.latitude) < region.span.latitudeDelta / 2
                    && abs($0.location.longitude - region.center.longitude) < region.span.longitudeDelta / 2
            })
        }
    }

    @Test func withNoActivitiesTheMapShowsManama() {
        #expect(NearbyActivitiesView.region(showing: []).center.latitude == NearbyActivitiesView.manama.center.latitude)
    }
}

@MainActor
struct GroupActivityModelTests {

    private func activity(participants: Int, capacity: Int) -> GroupActivity {
        var activity = SampleGroupActivities.activities(around: .now)[0]
        activity.participantCount = participants
        activity.capacity = capacity
        return activity
    }

    @Test func spotsLeftNeverGoesBelowZero() {
        #expect(activity(participants: 12, capacity: 20).spotsLeft == 8)
        #expect(activity(participants: 20, capacity: 20).isFull)
        #expect(activity(participants: 25, capacity: 20).spotsLeft == 0)
    }

    @Test func distanceFromAPointIsInMetres() {
        let sunsetWalk = SampleGroupActivities.activities(around: .now)[0]
        let samePlace = sunsetWalk.location.location
        let oneKmNorth = CLLocation(latitude: sunsetWalk.location.latitude + 0.009, longitude: sunsetWalk.location.longitude)

        #expect(sunsetWalk.distance(from: samePlace) < 1)
        #expect(abs(sunsetWalk.distance(from: oneKmNorth) - 1000) < 20)
    }
}

@MainActor
struct GroupActivityStoreTests {

    @Test func loadsActivitiesSoonestFirst() async {
        let store = GroupActivityStore()

        await store.load()

        #expect(store.hasLoaded)
        #expect(!store.didFailToLoad)
        #expect(store.activities.count == 6)
        let dates = store.activities.map(\.startDate)
        #expect(dates == dates.sorted())
    }

    @Test func joiningTakesASpotAndLeavingGivesItBack() async throws {
        let store = GroupActivityStore()
        await store.load()
        let walk = try #require(store.activity(id: "sunset-walk-bahrain-bay"))
        #expect(walk.participantCount == 12)

        try await store.join(walk)
        #expect(store.isJoined(walk))
        #expect(store.activity(id: walk.id)?.participantCount == 13)

        // Joining twice doesn't take a second spot.
        try await store.join(walk)
        #expect(store.activity(id: walk.id)?.participantCount == 13)

        try await store.leave(walk)
        #expect(!store.isJoined(walk))
        #expect(store.activity(id: walk.id)?.participantCount == 12)
    }

    @Test func joinsAreRememberedWhenTheStoreIsRecreated() async throws {
        // The service plays the part of the database: it outlives the store, like closing the app.
        let service = MockGroupActivityService()
        let first = GroupActivityStore(service: service)
        await first.load()
        let walk = try #require(first.activity(id: "sunset-walk-bahrain-bay"))
        try await first.join(walk)

        let second = GroupActivityStore(service: service)
        await second.load()

        #expect(second.isJoined(walk))
        #expect(second.activity(id: walk.id)?.participantCount == 13)
    }

    @Test func cannotJoinAFullActivity() async throws {
        let store = GroupActivityStore()
        await store.load()
        let full = try #require(store.activity(id: "family-walk-riffa"))
        #expect(full.isFull)

        await #expect(throws: GroupActivityError.full) {
            try await store.join(full)
        }
        #expect(!store.isJoined(full))
        #expect(store.activity(id: full.id)?.participantCount == 20)
    }

    @Test func filteringUsesTheStoresActivities() async {
        let store = GroupActivityStore()
        await store.load()

        #expect(store.activities(matching: .type(.cycle)).map(\.title) == ["Morning Ride"])
    }

    @Test func failedLoadIsReported() async {
        let store = GroupActivityStore(service: FailingGroupActivityService())

        await store.load()

        #expect(store.hasLoaded)
        #expect(store.didFailToLoad)
        #expect(store.activities.isEmpty)
    }
}

@MainActor
struct ActivityFormatTests {
    private let calendar = Calendar(identifier: .gregorian)

    private func date(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour)) ?? .now
    }

    @Test func todayAndTomorrowAreNamed() {
        let now = date(1, 9)

        #expect(ActivityFormat.when(date(1, 18), now: now, calendar: calendar).hasPrefix("Today"))
        #expect(ActivityFormat.when(date(2, 6), now: now, calendar: calendar).hasPrefix("Tomorrow"))
        #expect(!ActivityFormat.when(date(4, 6), now: now, calendar: calendar).hasPrefix("T"))
    }
}

/// Group activity service that always fails, to check the store reports load errors.
@MainActor
private struct FailingGroupActivityService: GroupActivityService {
    struct LoadError: Error {}

    func activities() async throws -> [GroupActivity] { throw LoadError() }
    func joinedActivityIDs() async throws -> Set<GroupActivity.ID> { throw LoadError() }
    func join(_ activityID: GroupActivity.ID) async throws -> GroupActivity { throw LoadError() }
    func leave(_ activityID: GroupActivity.ID) async throws -> GroupActivity { throw LoadError() }
}
