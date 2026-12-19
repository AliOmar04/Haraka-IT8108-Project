import Foundation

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
    var isFemale: Bool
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
    /// Hours of the day (0–23) when the expert is busy and cannot be booked.
    var busyHours: Set<Int>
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
    case online
    case inPerson
    case female
    case arabic
    case beginner
    /// Sessions up to 10 BD.
    case budget

    var id: Self { self }

    func matches(_ expert: Expert) -> Bool {
        switch self {
        case .online: expert.modes.contains(.online)
        case .inPerson: expert.modes.contains(.inPerson)
        case .female: expert.isFemale
        case .arabic: expert.languages.contains("Arabic")
        case .beginner: expert.levels.contains(.beginner)
        case .budget: expert.pricePerSession <= 10
        }
    }
}

/// Where a booking stands. A member's booking is a request until the expert accepts it.
enum BookingStatus: String, Hashable, Sendable, Codable {
    /// Sent to the expert, who has not answered yet. The hour is already held for the member.
    case requested
    case confirmed
    /// The expert said no. Declined bookings leave the member's list and free the hour.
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

    /// The moment the session ends.
    var end: Date { start.addingTimeInterval(TimeInterval(minutes * 60)) }
}
