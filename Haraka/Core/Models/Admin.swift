import Foundation

// Models for the Admin workspace (Feature 15): moderation reports, expert applications and the
// platform numbers on the overview.

/// How risky the AI thinks reported content is.
enum AIRiskLevel: Int, Comparable, Hashable, Sendable, Codable {
    case low
    case medium
    case high

    static func < (lhs: AIRiskLevel, rhs: AIRiskLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// What kind of content was reported.
enum ReportedContentKind: String, Hashable, Sendable, Codable {
    case post
    case message
}

/// What an admin can do about a report.
enum ModerationAction: String, CaseIterable, Hashable, Sendable, Codable {
    /// Hides the content for everyone. The author is told why.
    case removeContent
    /// Sends the author a warning and keeps the content.
    case warnAuthor
    /// Closes the report without action.
    case dismiss
    /// Suspends or bans the author. Closes the report.
    case sanctionAuthor
}

/// Why an admin removed content. The author is sent this reason (Screen 15.2).
enum RemovalReason: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case harassment
    case spam
    case inappropriate
    case misinformation
    case dangerous
    case other

    var id: Self { self }

    /// The name on the reason button.
    var title: LocalizedStringResource {
        switch self {
        case .harassment: "Harassment or bullying"
        case .spam: "Spam or advertising"
        case .inappropriate: "Inappropriate content"
        case .misinformation: "Misleading health advice"
        case .dangerous: "Dangerous advice"
        case .other: "Breaks the community rules"
        }
    }

    /// The sentence the author receives with the removal notice.
    var authorMessage: LocalizedStringResource {
        switch self {
        case .harassment: "We removed your content because it harassed or bullied another member."
        case .spam: "We removed your content because it was spam or advertising."
        case .inappropriate: "We removed your content because it was not appropriate for Haraka."
        case .misinformation: "We removed your content because it gave misleading health advice."
        case .dangerous: "We removed your content because it gave advice that could hurt someone."
        case .other: "We removed your content because it broke the community rules."
        }
    }
}

/// A post or message that members reported (Screen 15.2).
struct ModerationReport: Identifiable, Hashable, Sendable, Codable {
    enum Status: String, Hashable, Sendable, Codable {
        case open
        case removed
        case warned
        case dismissed
        /// The author was suspended or banned from this report.
        case sanctioned
    }

    /// The report number shown in the title, e.g. 2041.
    var id: Int
    var contentKind: ReportedContentKind
    var authorHandle: String
    /// Where the content appeared, e.g. "Community feed".
    var source: String
    var postedAt: Date
    var text: String
    var hasPhoto: Bool
    /// The reported post's photos, when it has any (real reports only).
    var photoURLs: [URL]?
    var reason: String
    var reporterCount: Int
    var aiRisk: AIRiskLevel
    /// Warnings the author has already received.
    var authorWarnings: Int
    var authorJoinedAt: Date
    var status: Status = .open
    /// The reason sent to the author once the content is removed.
    var removalReason: RemovalReason?
}

/// How long an account is suspended. A ban has no end date.
enum SuspensionDuration: Int, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case oneDay = 1
    case threeDays = 3
    case sevenDays = 7
    case thirtyDays = 30

    var id: Self { self }
    var days: Int { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .oneDay: "1 day"
        case .threeDays: "3 days"
        case .sevenDays: "7 days"
        case .thirtyDays: "30 days"
        }
    }
}

/// Why an account is suspended or banned. Sent to the user with the notice.
enum SanctionReason: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case repeatedViolations
    case harassment
    case spam
    case dangerousAdvice
    case fakeAccount
    case other

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .repeatedViolations: "Repeated rule violations"
        case .harassment: "Harassment or bullying"
        case .spam: "Spam or scams"
        case .dangerousAdvice: "Dangerous advice"
        case .fakeAccount: "Fake or impersonating account"
        case .other: "Other"
        }
    }
}

/// A suspension (for a set time) or a ban (until an admin lifts it) on one user (Screen 15.2, 15.4).
struct UserSanction: Identifiable, Hashable, Sendable, Codable {
    enum Kind: String, Hashable, Sendable, Codable {
        case suspension
        case ban
    }

    var id = UUID()
    var userHandle: String
    var kind: Kind
    var reason: SanctionReason
    /// An optional note for the user and the admin team.
    var note: String
    var startedAt: Date
    /// When a suspension ends. A ban has no end date.
    var endsAt: Date?
    /// The report that led to this decision, if any.
    var reportID: ModerationReport.ID?
    var isLifted = false
    /// The account it applies to, when known. Two people can share a handle, so this is what
    /// the decision is saved to.
    var userID: String?

    /// True while the user is locked out: not lifted, and not past the end of a suspension.
    func isActive(at date: Date) -> Bool {
        guard !isLifted else { return false }
        guard let endsAt else { return true }
        return endsAt > date
    }
}

/// Why a suspension or ban could not be saved.
enum SanctionError: Error, Equatable {
    /// The user is already suspended or banned. Lift that first, or ban them to replace a suspension.
    case alreadySanctioned
}

/// A certificate, ID or similar file an expert submitted.
struct SubmittedDocument: Identifiable, Hashable, Sendable, Codable {
    enum Kind: String, Hashable, Sendable, Codable {
        case certificate
        case identity
    }

    var id = UUID()
    var title: String
    /// File type, size and any extra detail, e.g. "PDF · 1.2 MB".
    var detail: String
    var kind: Kind
    /// Where the file is online (Cloudinary), for documents a real expert uploaded.
    var url: URL?
}

/// A coach or nutrition advisor waiting to be verified (Screen 15.3).
struct ExpertApplication: Identifiable, Hashable, Sendable, Codable {
    enum Status: String, Hashable, Sendable, Codable {
        case pending
        case approved
        case rejected
    }

    var id: String
    var name: String
    var kind: ExpertKind
    var appliedAt: Date
    var documents: [SubmittedDocument]
    var status: Status = .pending
    /// The note sent to the applicant when the application is rejected.
    var note = ""
    /// The listing this application belongs to in Find an Expert (Feature 14), when it exists already.
    var expertID: Expert.ID?
}

/// The standard checks an admin confirms before approving an expert.
enum VerificationCheck: String, CaseIterable, Identifiable, Hashable, Sendable {
    case certificateValid
    case nameMatchesID
    case profileAppropriate

    var id: Self { self }
}

/// Why a verification decision could not be saved.
enum VerificationError: Error, Equatable {
    /// Approving needs every check confirmed.
    case checklistIncomplete
    /// Rejecting needs a note that tells the applicant what to fix.
    case noteRequired
}

enum VerificationRules {
    /// Approving needs the applicant's documents and every check on the checklist.
    static func canApprove(checks: Set<VerificationCheck>, documents: [SubmittedDocument]) -> Bool {
        !documents.isEmpty && checks.count == VerificationCheck.allCases.count
    }

    /// Rejecting needs a note with some text.
    static func canReject(note: String) -> Bool {
        !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Accounts created on one day of the week, for the chart on the overview.
struct DailySignUps: Identifiable, Hashable, Sendable, Codable {
    /// 1 = Monday … 7 = Sunday.
    var weekday: Int
    var count: Int
    var id: Int { weekday }
}

/// What an admin can do about a flagged group.
enum GroupModerationAction: String, CaseIterable, Hashable, Sendable, Codable {
    /// Tells the group's owner to fix the problem. The group stays.
    case warnOwner
    /// Closes the group for everyone.
    case removeGroup
    /// Closes the flag without action.
    case dismiss
}

/// A community group that was flagged for review.
struct FlaggedGroup: Identifiable, Hashable, Sendable, Codable {
    enum Status: String, Hashable, Sendable, Codable {
        case open
        case warned
        case removed
        case dismissed
    }

    var id: String
    var name: String
    var reason: String
    var memberCount: Int
    var status: Status = .open
}

/// One account on the admin's Users tab (Screen 15.5).
struct AdminUser: Identifiable, Hashable, Sendable {
    /// The account's id (its Firebase user id).
    var id: String
    var name: String
    /// "user_" and the name, the way reports and decisions show a person.
    var handle: String
    var role: UserRole
}

/// Whether an account can use Haraka right now, for the Users tab.
enum AdminUserStatus: String, CaseIterable, Identifiable, Hashable, Sendable {
    case active
    case suspended
    case banned

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .active: "Active"
        case .suspended: "Suspended"
        case .banned: "Banned"
        }
    }
}

/// Platform numbers on the Admin Overview (Screen 15.1). Open reports and pending experts are not
/// stored here; they are counted from the reports and applications.
struct PlatformStats: Hashable, Sendable, Codable {
    /// Every account, members and staff.
    var totalUsers: Int
    /// Accounts created in the last 7 days.
    var newThisWeek: Int
    /// Accounts created on each day of this week, Monday to Sunday.
    var dailySignUps: [DailySignUps]

    static let empty = PlatformStats(totalUsers: 0, newThisWeek: 0, dailySignUps: [])
}
