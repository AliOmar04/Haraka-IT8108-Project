import Foundation

/// In-memory group activity service with sample activities around Bahrain, based on the
/// mockups (Screens 5.1 and 5.2). Joins are kept until the app quits.
final class MockGroupActivityService: GroupActivityService {

    private var stored: [GroupActivity]
    private var joined: Set<GroupActivity.ID> = []

    /// - Parameter now: the reference date for the sample start times (injectable for tests).
    init(now: Date = .now) {
        stored = SampleGroupActivities.activities(around: now)
    }

    func activities() async throws -> [GroupActivity] {
        stored.sorted { $0.startDate < $1.startDate }
    }

    func joinedActivityIDs() async throws -> Set<GroupActivity.ID> {
        joined
    }

    func join(_ activityID: GroupActivity.ID) async throws -> GroupActivity {
        guard let index = stored.firstIndex(where: { $0.id == activityID }) else {
            throw GroupActivityError.notFound
        }
        guard !stored[index].isFull else { throw GroupActivityError.full }
        stored[index].participantCount += 1
        joined.insert(activityID)
        return stored[index]
    }

    func leave(_ activityID: GroupActivity.ID) async throws -> GroupActivity {
        guard let index = stored.firstIndex(where: { $0.id == activityID }) else {
            throw GroupActivityError.notFound
        }
        stored[index].participantCount = max(stored[index].participantCount - 1, 0)
        joined.remove(activityID)
        return stored[index]
    }
}

/// Sample activities at real places in Bahrain, for the demo and previews.
enum SampleGroupActivities {

    /// The sample activities with ids that include today's date, e.g. `corniche-5k-run-20261202`.
    /// Firestore gets these, so a later seeding creates new documents instead of overwriting
    /// (and resetting the spots of) activities that members already joined.
    ///
    /// The one that starts in a few minutes also has the hour in its id, so it can be added again
    /// later the same day. The others are added once a day.
    static func seeded(on now: Date) -> [GroupActivity] {
        let date = Calendar.current.dateComponents([.year, .month, .day, .hour], from: now)
        let day = String(format: "%04d%02d%02d", date.year ?? 0, date.month ?? 0, date.day ?? 0)
        let hour = String(format: "%02d", date.hour ?? 0)
        return activities(around: now).map { activity in
            var seeded = activity
            seeded.id = "\(activity.id)-\(day)"
            if hasOpenSession(activity, now: now) { seeded.id += hour }
            return seeded
        }
    }

    /// `true` when fewer than three activities are left, or none has a live session open now.
    static func needsMore(_ upcoming: [GroupActivity], now: Date) -> Bool {
        upcoming.count < 3 || !upcoming.contains { hasOpenSession($0, now: now) }
    }

    private static func hasOpenSession(_ activity: GroupActivity, now: Date) -> Bool {
        activity.route.count > 1 && LiveSessionMath.isOpen(startDate: activity.startDate, now: now)
    }

    /// Six activities over the next three days, relative to `now`.
    static func activities(around now: Date) -> [GroupActivity] {
        let calendar = Calendar.current
        /// The next full hour after `now`, plus `hours`.
        func laterToday(_ hours: Int) -> Date {
            let nextHour = calendar.nextDate(after: now, matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? now
            return nextHour.addingTimeInterval(TimeInterval(hours) * 3600)
        }
        /// `days` from today at `hour`:`minute`.
        func day(_ days: Int, at hour: Int, _ minute: Int = 0) -> Date {
            let start = calendar.startOfDay(for: now)
            let date = calendar.date(byAdding: .day, value: days, to: start) ?? start
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date) ?? date
        }
        func points(_ pairs: [(Double, Double)]) -> [GeoPoint] {
            pairs.map { GeoPoint(latitude: $0.0, longitude: $0.1) }
        }

        return [
            GroupActivity(
                id: "sunset-walk-bahrain-bay", title: "Waterfront Walk", place: "Bahrain Bay",
                type: .walk, level: .easy,
                host: ActivityHost(name: "Coach Ali H.", isVerifiedCoach: true, rating: 4.8),
                startDate: now.addingTimeInterval(20 * 60), distanceKm: 5, routeNote: "flat route", pace: "10–11 min/km",
                meetingPoint: "Bahrain Bay gate 2",
                location: GeoPoint(latitude: 26.2448, longitude: 50.5745),
                route: points([(26.2448, 50.5745), (26.2462, 50.5780), (26.2470, 50.5818), (26.2472, 50.5858), (26.2462, 50.5895)]),
                participantCount: 12, capacity: 20, isWomenOnly: false,
                safetyNote: "Feels like 22°C at start time · 2 water stations on route"
            ),
            GroupActivity(
                id: "corniche-5k-run", title: "5K Run", place: "Manama Corniche",
                type: .run, level: .moderate,
                host: ActivityHost(name: "Haraka Run Club", isVerifiedCoach: false, rating: 4.6),
                startDate: laterToday(2), distanceKm: 5, routeNote: "lit seafront path", pace: "6–7 min/km",
                meetingPoint: "Corniche fountain",
                location: GeoPoint(latitude: 26.2378, longitude: 50.5862),
                route: points([(26.2378, 50.5862), (26.2396, 50.5905), (26.2410, 50.5950), (26.2425, 50.5990)]),
                participantCount: 18, capacity: 25, isWomenOnly: false,
                safetyNote: "Bring water · the route is lit after sunset"
            ),
            GroupActivity(
                id: "sunrise-yoga-arad-fort", title: "Sunrise Yoga", place: "Arad Fort",
                type: .yoga, level: .easy,
                host: ActivityHost(name: "Coach Noor A.", isVerifiedCoach: true, rating: 4.9),
                startDate: day(1, at: 6), distanceKm: nil, routeNote: nil, pace: nil,
                meetingPoint: "Arad Fort lawn",
                location: GeoPoint(latitude: 26.2537, longitude: 50.6262),
                route: [],
                participantCount: 8, capacity: 15, isWomenOnly: true,
                safetyNote: "Mats provided · shaded lawn"
            ),
            GroupActivity(
                id: "seef-morning-ride", title: "Morning Ride", place: "Seef",
                type: .cycle, level: .moderate,
                host: ActivityHost(name: "Coach Hamad K.", isVerifiedCoach: true, rating: 4.7),
                startDate: day(1, at: 6, 30), distanceKm: 20, routeNote: "coastal loop", pace: "22–25 km/h",
                meetingPoint: "Seef Mall north car park",
                location: GeoPoint(latitude: 26.2364, longitude: 50.5355),
                route: points([(26.2364, 50.5355), (26.2412, 50.5300), (26.2468, 50.5242), (26.2420, 50.5180)]),
                participantCount: 6, capacity: 12, isWomenOnly: false,
                safetyNote: "Helmets required · water stop at halfway"
            ),
            GroupActivity(
                id: "ladies-walk-arad-bay", title: "Ladies' Evening Walk", place: "Arad Bay",
                type: .walk, level: .easy,
                host: ActivityHost(name: "Coach Noor A.", isVerifiedCoach: true, rating: 4.9),
                startDate: day(2, at: 18), distanceKm: 4, routeNote: "flat route", pace: "11–12 min/km",
                meetingPoint: "Arad Bay park entrance",
                location: GeoPoint(latitude: 26.2490, longitude: 50.6180),
                route: points([(26.2490, 50.6180), (26.2508, 50.6205), (26.2520, 50.6236), (26.2512, 50.6268)]),
                participantCount: 9, capacity: 20, isWomenOnly: true,
                safetyNote: nil
            ),
            GroupActivity(
                id: "family-walk-riffa", title: "Family Walk", place: "Riffa Views",
                type: .walk, level: .easy,
                host: ActivityHost(name: "Fatima S.", isVerifiedCoach: false, rating: nil),
                startDate: day(2, at: 17), distanceKm: 3, routeNote: "pushchair friendly", pace: "relaxed",
                meetingPoint: "Riffa Views clubhouse",
                location: GeoPoint(latitude: 26.1120, longitude: 50.5850),
                route: points([(26.1120, 50.5850), (26.1138, 50.5872), (26.1150, 50.5901)]),
                participantCount: 20, capacity: 20, isWomenOnly: false,
                safetyNote: nil
            ),
        ]
    }
}
