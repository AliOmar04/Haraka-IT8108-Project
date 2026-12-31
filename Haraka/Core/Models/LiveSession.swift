import CoreLocation
import Foundation
import MapKit

// Live Group Session models (Feature 5, Screen 5.3). Plain value types, `Codable` like the rest.

/// One member taking part in a live session, as everyone else sees them.
struct LiveParticipant: Identifiable, Hashable, Sendable, Codable {
    /// The member's id.
    var id: String
    var name: String
    /// Where the member is now. `nil` until their first position arrives.
    var position: GeoPoint?
    /// How far the member has gone since the session started.
    var distanceKm: Double
}

/// A message in the session: chat, or an SOS.
struct LiveMessage: Identifiable, Hashable, Sendable, Codable {
    enum Kind: String, Hashable, Sendable, Codable {
        case chat
        case sos
    }

    var id: String
    var authorID: String
    var authorName: String
    var text: String
    var sentAt: Date
    var kind: Kind = .chat
    /// Where the author was. Only an SOS carries it.
    var location: GeoPoint?
}

/// One row of the leaderboard.
struct LeaderboardRow: Identifiable, Hashable {
    var rank: Int
    var participant: LiveParticipant
    var isYou: Bool

    var id: String { participant.id }
}

/// The calculations behind the live session. Kept apart from the screen so they can be tested.
enum LiveSessionMath {

    /// How long before the start a live session can be opened.
    static let opensBefore: TimeInterval = 30 * 60
    /// How long after the start it stays open.
    static let closesAfter: TimeInterval = 4 * 3600
    /// Movements shorter than this are GPS noise, not walking.
    static let minimumStepMetres = 3.0
    /// A longer jump between two positions is the phone correcting a rough first fix or a simulated
    /// location that changed, not the member moving.
    static let maximumStepMetres = 500.0
    /// A member who hasn't sent a position for this long is no longer shown.
    static let staleAfter: TimeInterval = 120

    /// `true` from 30 minutes before the start until four hours after it.
    static func isOpen(startDate: Date, now: Date) -> Bool {
        let seconds = now.timeIntervalSince(startDate)
        return seconds >= -opensBefore && seconds <= closesAfter
    }

    /// Everyone ranked by distance, the furthest first. Equal distances are ordered by name so
    /// the list doesn't jump around. `you` is marked as the member's own row.
    static func leaderboard(_ participants: [LiveParticipant], you: String) -> [LeaderboardRow] {
        let sorted = participants.sorted {
            $0.distanceKm != $1.distanceKm ? $0.distanceKm > $1.distanceKm : $0.name < $1.name
        }
        return sorted.enumerated().map { index, participant in
            LeaderboardRow(rank: index + 1, participant: participant, isYou: participant.id == you)
        }
    }

    /// The short list shown on the map screen: the top `limit` rows, plus the member's own row
    /// if they are further down, so they can always find themselves.
    static func miniLeaderboard(_ rows: [LeaderboardRow], limit: Int = 2) -> [LeaderboardRow] {
        let top = Array(rows.prefix(limit))
        if let you = rows.first(where: \.isYou), !top.contains(where: \.isYou) {
            return top + [you]
        }
        return top
    }

    /// Seconds per kilometre, or `nil` before the member has gone far enough to measure.
    static func paceSecondsPerKm(distanceKm: Double, elapsed: TimeInterval) -> Double? {
        guard distanceKm >= 0.05, elapsed > 0 else { return nil }
        return elapsed / distanceKm
    }

    /// Kilometres per hour, or `nil` before the member has gone far enough to measure.
    static func speedKmh(distanceKm: Double, elapsed: TimeInterval) -> Double? {
        guard distanceKm >= 0.05, elapsed > 0 else { return nil }
        return distanceKm / (elapsed / 3600)
    }

    /// "9'12\"" for 552 seconds per kilometre.
    static func paceText(_ secondsPerKm: Double?) -> String {
        guard let secondsPerKm else { return "–" }
        let total = Int(secondsPerKm.rounded())
        return "\(total / 60)'\(String(format: "%02d", total % 60))\""
    }

    /// "22:05", or "1:02:05" once an hour has passed.
    static func clockText(_ seconds: TimeInterval) -> String {
        let total = max(Int(seconds), 0)
        let (hours, minutes, secs) = (total / 3600, total % 3600 / 60, total % 60)
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%02d:%02d", minutes, secs)
    }

    /// The part of the map that shows a whole route, with room at the edges for the pins and
    /// their labels ("Start" and "Finish").
    static func region(fitting route: [GeoPoint]) -> MKCoordinateRegion {
        guard let first = route.first else {
            return MKCoordinateRegion(
                center: LocationProvider.fallback.coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
            )
        }
        let latitudes = route.map(\.latitude), longitudes = route.map(\.longitude)
        let (minLat, maxLat) = (latitudes.min() ?? first.latitude, latitudes.max() ?? first.latitude)
        let (minLon, maxLon) = (longitudes.min() ?? first.longitude, longitudes.max() ?? first.longitude)
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2),
            span: MKCoordinateSpan(
                latitudeDelta: max((maxLat - minLat) * 1.6, 0.01),
                longitudeDelta: max((maxLon - minLon) * 1.6, 0.01)
            )
        )
    }

    /// Length of a route in metres.
    static func length(of route: [GeoPoint]) -> Double {
        zip(route, route.dropFirst()).reduce(0) { $0 + $1.0.location.distance(from: $1.1.location) }
    }

    /// The point `metres` along the route, or the finish if that is further than the route goes.
    static func point(onRoute route: [GeoPoint], atMetres metres: Double) -> GeoPoint? {
        guard var previous = route.first else { return nil }
        var remaining = max(metres, 0)
        for next in route.dropFirst() {
            let leg = previous.location.distance(from: next.location)
            if remaining <= leg, leg > 0 {
                let fraction = remaining / leg
                return GeoPoint(
                    latitude: previous.latitude + (next.latitude - previous.latitude) * fraction,
                    longitude: previous.longitude + (next.longitude - previous.longitude) * fraction
                )
            }
            remaining -= leg
            previous = next
        }
        return previous
    }
}
