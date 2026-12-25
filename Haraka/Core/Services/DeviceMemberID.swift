import Foundation

/// A member id that belongs to this phone, for the Debug role picker. Its sample users are the same on
/// every phone, so without this id one phone's joins would show up as "Joined" on all the others.
/// Real accounts (Feature 1) use their Firebase user id instead.
///
/// The id is created the first time it is needed and kept in `UserDefaults`, so it stays the same
/// when the app is closed and opened again.
enum DeviceMemberID {
    private static let key = "haraka.deviceMemberID"
    /// Every phone's member id starts with this, which tells it from an account's id.
    static let prefix = "device-"

    static func current(defaults: UserDefaults = .standard) -> String {
        if let saved = defaults.string(forKey: key) { return saved }
        let new = "\(prefix)\(UUID().uuidString)"
        defaults.set(new, forKey: key)
        return new
    }
}
