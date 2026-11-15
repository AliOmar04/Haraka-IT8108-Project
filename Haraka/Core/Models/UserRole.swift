import Foundation

/// The four HARAKA user roles. Each role gets its own tab bar and home screen after sign-in.
enum UserRole: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case member
    case coach
    case advisor
    case admin

    var id: Self { self }

    /// Short localised role name.
    var title: LocalizedStringResource {
        switch self {
        case .member: "Member"
        case .coach: "Coach"
        case .advisor: "Advisor"
        case .admin: "Admin"
        }
    }
}
