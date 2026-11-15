import Foundation

/// A signed-in HARAKA user.
struct User: Identifiable, Hashable, Sendable {
    /// Stable identifier from the session backend (a string, so a future Firebase UID fits).
    let id: String
    var name: String
    var role: UserRole
}
