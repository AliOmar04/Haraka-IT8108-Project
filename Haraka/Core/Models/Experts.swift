import Foundation

extension Expert {
    /// Listed under the "Female coach" filter.
    var isFemale: Bool { gender == .female }
}

/// Kinds of expert a member can find (Feature 14). Each has its own tab in the Find an Expert screen.
enum ExpertKind: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case fitnessCoach
    case nutritionAdvisor

    var id: Self { self }
}

/// A verified fitness coach or nutrition advisor a member can book (Feature 14).
struct Expert: Identifiable, Hashable, Sendable, Codable {
    var id: String
    var name: String
    var kind: ExpertKind
    /// Shows the shield badge. Set by an Admin during expert verification (Feature 15).
    var isVerified: Bool
    /// From the expert's own account (`users/{uid}` `gender`), shown to members when they book.
    /// Nil when the expert hasn't chosen one yet.
    var gender: Gender?
    var specialties: [String]
    var languages: [String]
    /// Levels of member the expert works with.
    var levels: Set<ProgramLevel>
    /// Session types the expert offers.
    var modes: Set<CoachSession.Mode>
    /// Price of one session, in Bahraini dinars.
    var pricePerSession: Int
    var rating: Double
    var reviewCount: Int
    var yearsExperience: Int
    var clientCount: Int
    var credentials: [String]
    var bio: String
    var reviews: [ExpertReview]
    /// Hours of the day (0–23) the expert has switched off on every working day.
    var busyHours: Set<Int>
    /// The expert's own working hours for each weekday (1 = Sunday … 7 = Saturday). A weekday that is
    /// missing is a day off. Defaults to every day, 8 AM to 9 PM.
    var workingHours: [Int: HourRange] = HourRange.everyDay(8, 21)
    /// Single start times the expert has made unavailable, for example for an appointment.
    var unavailableSlots: Set<Date> = []
    /// The gym the expert works from, or nil. A gym's opening hours limit when its coaches can be
    /// booked; the expert's own working hours apply on top of them.
    var gymID: Gym.ID?
}

/// A span of whole hours in one day, from `open` up to (not including) `close`. 8 and 21 mean 8 AM to 9 PM.
struct HourRange: Hashable, Sendable, Codable {
    var open: Int
    var close: Int

    /// The same range on all seven weekdays.
    static func everyDay(_ open: Int, _ close: Int) -> [Int: HourRange] {
        Dictionary(uniqueKeysWithValues: (1...7).map { ($0, HourRange(open: open, close: close)) })
    }

    /// True when a session from `startMinute` to `endMinute` (minutes after midnight) fits inside.
    func fits(startMinute: Int, endMinute: Int) -> Bool {
        open * 60 <= startMinute && endMinute <= close * 60
    }
}

/// A gym that coaches work from. Its opening hours are kept apart from each coach's own availability.
struct Gym: Identifiable, Hashable, Sendable, Codable {
    var id: String
    var name: String
    /// Opening hours for each weekday (1 = Sunday … 7 = Saturday). A missing weekday means closed.
    var openingHours: [Int: HourRange]
}

/// A review from a verified client, shown on the Expert Profile.
struct ExpertReview: Identifiable, Hashable, Sendable, Codable {
    var id = UUID()
    var authorName: String
    var rating: Int
    var text: String
    var date: Date
}

/// Filters on the Find an Expert screen. Several filters can be on at once; an expert must match all of them.
enum ExpertFilter: String, CaseIterable, Identifiable, Hashable, Sendable {
    case female
    case arabic
    case beginner
    /// Sessions up to 10 BD.
    case budget

    var id: Self { self }

    func matches(_ expert: Expert) -> Bool {
        switch self {
        case .female: expert.isFemale
        case .arabic: expert.languages.contains("Arabic")
        case .beginner: expert.levels.contains(.beginner)
        case .budget: expert.pricePerSession <= 10
        }
    }
}

/// Where a booking stands. A member's booking is a request until the expert accepts it.
enum BookingStatus: String, Hashable, Sendable, Codable {
    /// Sent to the expert, who has not answered yet. The hour is already held for the member, and the
    /// request counts toward the member's limits like a confirmed session.
    case requested
    case confirmed
    /// The expert said no, or a session was cancelled. These leave the member's list, free the hour
    /// and no longer count toward any limit.
    case declined
}

/// A session a member has booked with an expert (Feature 14, Screen 14.3).
struct Booking: Identifiable, Hashable, Sendable, Codable {
    var id = UUID()
    var expertID: Expert.ID
    var start: Date
    var minutes: Int
    var mode: CoachSession.Mode
    var price: Int
    /// Optional information for the expert, for example an injury.
    var note: String
    var status: BookingStatus = .requested
    /// The star rating (1–5) the member gave after the session, or nil until they review it.
    var reviewRating: Int?
    /// The account that booked, and its name, so the expert sees who is coming and the answer
    /// reaches the right member. Empty in sample-data runs, where one phone plays every role.
    var memberID: String = ""
    var memberName: String = ""

    /// The moment the session ends.
    var end: Date { start.addingTimeInterval(TimeInterval(minutes * 60)) }

    /// True when the two sessions share any time. A session that starts exactly when another ends
    /// (back to back) does not overlap it.
    func overlaps(_ other: Booking) -> Bool {
        start < other.end && other.start < end
    }
}
