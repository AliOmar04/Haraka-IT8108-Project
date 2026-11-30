import CoreLocation
import Observation

/// Finds the member's location once, for "1.2 km away" on the activity map.
///
/// Uses Core Location's async API: `CLServiceSession` asks for "When In Use" permission the
/// first time, and `CLLocationUpdate.liveUpdates()` delivers locations as an async sequence,
/// so there is no delegate to manage. The location is only read while the map is open.
@Observable
final class LocationProvider {
    /// The member's location, or `nil` until it is known (or if permission was refused).
    private(set) var location: CLLocation?
    /// `true` if the member refused location access, so the app shows a note instead.
    private(set) var isDenied = false

    /// Where distances are measured from when the real location isn't available:
    /// central Manama.
    static let fallback = CLLocation(latitude: 26.2285, longitude: 50.5860)

    /// The location to measure distances from.
    var currentOrFallback: CLLocation { location ?? Self.fallback }

    /// Asks for permission if needed, then waits for the first location fix.
    func requestLocation() async {
        let session = CLServiceSession(authorization: .whenInUse)
        defer { session.invalidate() }
        do {
            for try await update in CLLocationUpdate.liveUpdates() {
                if let location = update.location {
                    self.location = location
                    isDenied = false
                    return
                }
                if update.authorizationDenied || update.authorizationDeniedGlobally {
                    isDenied = true
                    return
                }
            }
        } catch {
            // Location isn't essential: the map still works with the fallback point.
        }
    }
}
