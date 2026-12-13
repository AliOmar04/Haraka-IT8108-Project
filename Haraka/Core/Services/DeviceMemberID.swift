import Foundation

/// A member id that belongs to this phone, used until real sign-in (Feature 1) gives every member
/// a Firebase user id. Without it every phone would be the same "member", so one phone's joins
/// would show up as "Joined" on all the others, and the Live Group Session couldn't tell people apart.
///
/// The id is created the first time it is needed and kept in `UserDefaults`, so it stays the same
/// when the app is closed and opened again.
enum DeviceMemberID {
    private static let key = "haraka.deviceMemberID"
    /// Every phone's member id starts with this, which tells it from a sample member's id.
    static let prefix = "device-"

    static func current(defaults: UserDefaults = .standard) -> String {
        if let saved = defaults.string(forKey: key) { return saved }
        let new = "\(prefix)\(UUID().uuidString)"
        defaults.set(new, forKey: key)
        return new
    }
}
