import CoreLocation
import Foundation

/// Shares the member's progress with the group during a live session, and brings the group's
/// positions and messages back. `LiveSessionStore` depends on this protocol, so the sample-data
/// mock and the Firestore-backed service are interchangeable.
protocol LiveSessionService {
    /// The signed-in member's id, so the screen can tell which participant is "You".
    var memberID: String { get }

    /// Everyone taking part right now (including the member), as they change, until the caller
    /// stops listening.
    func participants(in activity: GroupActivity) -> AsyncStream<[LiveParticipant]>

    /// The latest messages, oldest first, as they change, until the caller stops listening.
    func messages(in activity: GroupActivity) -> AsyncStream<[LiveMessage]>

    /// Tells the group where the member is and how far they have gone.
    func share(_ me: LiveParticipant, in activity: GroupActivity) async throws

    /// Takes the member off everyone's map (they paused or ended).
    func stopSharing(in activity: GroupActivity) async throws

    /// Sends a chat message or an SOS to the group. A chat message from a suspended or banned
    /// member throws `LiveSessionError.suspended`. An SOS is always allowed.
    func send(_ message: LiveMessage, in activity: GroupActivity) async throws
}

enum LiveSessionError: Error {
    /// An admin suspended or banned the member (Feature 15).
    case suspended
}

/// What the phone says about where the member is.
enum PositionUpdate: Hashable, Sendable {
    case position(GeoPoint)
    /// The member refused location access, or turned it off in Settings.
    case denied
}

/// Where the member's own positions come from.
protocol PositionSource {
    /// The member's positions as they move, until the caller stops listening.
    func positions(for activity: GroupActivity) -> AsyncStream<PositionUpdate>
}

/// The phone's real GPS, through Core Location's async API (no delegate to manage).
/// "When In Use" permission is asked the first time, and positions are only read while the
/// session screen is open.
struct GPSPositionSource: PositionSource {
    func positions(for activity: GroupActivity) -> AsyncStream<PositionUpdate> {
        AsyncStream { continuation in
            let task = Task {
                let session = CLServiceSession(authorization: .whenInUse)
                defer { session.invalidate() }
                do {
                    for try await update in CLLocationUpdate.liveUpdates() {
                        if let location = update.location {
                            continuation.yield(.position(GeoPoint(
                                latitude: location.coordinate.latitude,
                                longitude: location.coordinate.longitude
                            )))
                        } else if update.authorizationDenied || update.authorizationDeniedGlobally {
                            continuation.yield(.denied)
                        }
                    }
                } catch {
                    // No location: the screen keeps showing the last position it had.
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
