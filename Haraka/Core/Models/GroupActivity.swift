import CoreLocation
import Foundation

// Group activity models (Feature 5 · Live Group Activities). Plain value types, `Codable` so they
// can be stored in Firestore as they are.

/// The kinds of group activity, matching the filter chips on Screen 5.1.
enum ActivityType: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case walk
    case run
    case cycle
    case yoga

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .walk: "Walk"
        case .run: "Run"
        case .cycle: "Cycle"
        case .yoga: "Yoga"
        }
    }

    /// What a live session of this activity is saved as in the member's workouts.
    var workoutKind: WorkoutKind {
        switch self {
        case .walk: .walk
        case .run: .outdoorRun
        case .cycle: .cycle
        case .yoga: .yoga
        }
    }

    var symbol: AppSymbol {
        switch self {
        case .walk: .walk
        case .run: .run
        case .cycle: .cycle
        case .yoga: .mind
        }
    }
}

/// How demanding an activity is.
enum ActivityLevel: String, CaseIterable, Hashable, Sendable, Codable {
    case easy
    case moderate
    case hard

    var title: LocalizedStringResource {
        switch self {
        case .easy: "Easy"
        case .moderate: "Moderate"
        case .hard: "Hard"
        }
    }
}

/// A point on the map. (`CLLocationCoordinate2D` is not `Codable`, so the model stores this.)
struct GeoPoint: Hashable, Sendable, Codable {
    var latitude: Double
    var longitude: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var location: CLLocation {
        CLLocation(latitude: latitude, longitude: longitude)
    }
}

/// Who organises an activity: a member, or a coach verified by an Admin (Feature 15).
struct ActivityHost: Hashable, Sendable, Codable {
    var name: String
    var isVerifiedCoach: Bool
    /// Average rating out of 5, if the host has been rated.
    var rating: Double?
}

/// A group walk, run, ride or class that members can join (Screens 5.1 and 5.2).
struct GroupActivity: Identifiable, Hashable, Sendable, Codable {
    var id: String
    var title: String
    /// Area name shown after the title, e.g. "Bahrain Bay".
    var place: String
    var type: ActivityType
    var level: ActivityLevel
    var host: ActivityHost
    var startDate: Date
    /// Route length, or `nil` for activities that stay in one place (e.g. yoga).
    var distanceKm: Double?
    /// e.g. "flat route".
    var routeNote: String?
    /// e.g. "10–11 min/km".
    var pace: String?
    var meetingPoint: String
    var location: GeoPoint
    /// The planned route, start to finish. Empty for activities without a route.
    var route: [GeoPoint]
    var participantCount: Int
    var capacity: Int
    var isWomenOnly: Bool
    /// The host's heat and safety note, e.g. "Feels like 34°C at start time · 2 water stations".
    var safetyNote: String?

    var spotsLeft: Int { max(capacity - participantCount, 0) }

    var isFull: Bool { spotsLeft == 0 }

    /// Straight-line distance from `location` to the meeting point, in metres.
    func distance(from location: CLLocation) -> CLLocationDistance {
        self.location.location.distance(from: location)
    }
}

/// The filter chips on Screen 5.1: all activities, one type, or women-only groups.
enum ActivityFilter: Hashable, Identifiable {
    case all
    case type(ActivityType)
    case womenOnly

    static var allCases: [ActivityFilter] {
        [.all] + ActivityType.allCases.map { .type($0) } + [.womenOnly]
    }

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .all: "All"
        case .type(let type): type.title
        case .womenOnly: "Women-only"
        }
    }

    /// Stable name for UI tests, e.g. "all", "run", "womenOnly".
    var identifier: String {
        switch self {
        case .all: "all"
        case .type(let type): type.rawValue
        case .womenOnly: "womenOnly"
        }
    }

    func matches(_ activity: GroupActivity) -> Bool {
        switch self {
        case .all: true
        case .type(let type): activity.type == type
        case .womenOnly: activity.isWomenOnly
        }
    }
}
