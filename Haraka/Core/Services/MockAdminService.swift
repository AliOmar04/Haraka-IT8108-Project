import Foundation

/// Sample reports, applications and platform numbers matching the Feature 15 mockups.
final class MockAdminService: AdminService {
    private let now: () -> Date

    init(now: @escaping () -> Date = { .now }) {
        self.now = now
    }

    func platformStats() async throws -> PlatformStats {
        SampleAdmin.stats
    }

    func reports() async throws -> [ModerationReport] {
        SampleAdmin.reports(now: now())
    }

    func applications() async throws -> [ExpertApplication] {
        SampleAdmin.applications(now: now())
    }

    func flaggedGroups() async throws -> [FlaggedGroup] {
        SampleAdmin.flaggedGroups
    }

    func sanctions() async throws -> [UserSanction] {
        SampleAdmin.sanctions(now: now())
    }

    func save(_ sanction: UserSanction) async throws {}

    func users() async throws -> [AdminUser] {
        SampleAdmin.users
    }

    func lift(_ sanctionID: UserSanction.ID) async throws {}

    func resolve(_ reportID: ModerationReport.ID, with action: ModerationAction) async throws {}

    func resolve(_ reportID: ModerationReport.ID, with action: ModerationAction, removalReason: RemovalReason?) async throws {}

    func decide(_ applicationID: ExpertApplication.ID, approved: Bool, note: String) async throws {}
}

/// The sample moderation queue. Names and messages are made up.
enum SampleAdmin {
    static let stats = PlatformStats(
        totalUsers: 12_480,
        newThisWeek: 640,
        // Monday to Sunday, adding up to the 640 new this week. Saturday is the busiest day.
        dailySignUps: [
            DailySignUps(weekday: 1, count: 70),
            DailySignUps(weekday: 2, count: 85),
            DailySignUps(weekday: 3, count: 80),
            DailySignUps(weekday: 4, count: 95),
            DailySignUps(weekday: 5, count: 90),
            DailySignUps(weekday: 6, count: 120),
            DailySignUps(weekday: 7, count: 100),
        ]
    )

    /// Sample accounts for the Users tab: the people in the sample reports and decisions, and a few
    /// more. Their handles match the reports, so a sample decision shows on the right person.
    static let users: [AdminUser] = [
        ("user-fit99", "Fit99", UserRole.member), ("user-slimfast", "SlimFast", .member),
        ("user-gymtroll", "GymTroll", .member), ("user-growfast", "GrowFast", .member),
        ("user-runner22", "Runner22", .member), ("user-proteinhub", "ProteinHub", .member),
        ("user-boost77", "Boost77", .member), ("user-spamking", "SpamKing", .member),
        ("user-fakecoach", "FakeCoach", .coach), ("user-sara", "Sara M.", .member),
        ("user-lina", "Lina K.", .coach), ("user-yousef", "Yousef A.", .advisor),
    ].map { id, name, role in
        AdminUser(id: id, name: name, handle: "user_" + name.lowercased().filter { $0.isLetter || $0.isNumber }, role: role)
    }

    static let flaggedGroups = [
        FlaggedGroup(id: "group-deals", name: "Daily Shred Deals", reason: "Spam", memberCount: 128),
        FlaggedGroup(id: "group-quickfix", name: "Quick Fix Diets", reason: "Unsafe advice", memberCount: 342),
    ]

    /// Two earlier decisions, so the Users tab has something to show: a spammer suspended for a few
    /// more days, and a banned account.
    static func sanctions(now: Date) -> [UserSanction] {
        [
            UserSanction(
                userHandle: "user_spamking", kind: .suspension, reason: .spam, note: "",
                startedAt: now.addingTimeInterval(-2 * 86_400), endsAt: now.addingTimeInterval(5 * 86_400)
            ),
            UserSanction(
                userHandle: "user_fakecoach", kind: .ban, reason: .fakeAccount, note: "Pretended to be a verified coach.",
                startedAt: now.addingTimeInterval(-9 * 86_400), endsAt: nil
            ),
        ]
    }

    static func reports(now: Date) -> [ModerationReport] {
        let hour: TimeInterval = 3_600
        let day: TimeInterval = 86_400
        return [
            ModerationReport(
                id: 2041, contentKind: .post, authorHandle: "user_fit99", source: "Community feed",
                postedAt: now - 3 * hour,
                text: "Lose 10 kg in a week with these pills! DM me to order.",
                hasPhoto: true, reason: "Spam and misleading health claims", reporterCount: 5, aiRisk: .high,
                authorWarnings: 2, authorJoinedAt: now - 270 * day
            ),
            ModerationReport(
                id: 2040, contentKind: .post, authorHandle: "user_slimfast", source: "Community feed",
                postedAt: now - 5 * hour,
                text: "Eat one apple a day for a month. It works every time, no matter what.",
                hasPhoto: false, reason: "Unsafe health advice", reporterCount: 4, aiRisk: .high,
                authorWarnings: 1, authorJoinedAt: now - 120 * day
            ),
            ModerationReport(
                id: 2038, contentKind: .message, authorHandle: "user_gymtroll", source: "Group chat",
                postedAt: now - day,
                text: "You people are so lazy. Just delete the app and stop wasting everyone's time.",
                hasPhoto: false, reason: "Harassment", reporterCount: 3, aiRisk: .medium,
                authorWarnings: 0, authorJoinedAt: now - 45 * day
            ),
            ModerationReport(
                id: 2037, contentKind: .post, authorHandle: "user_growfast", source: "Community feed",
                postedAt: now - 8 * hour,
                text: "Follow my page for free followers!!! Link in my bio.",
                hasPhoto: false, reason: "Spam", reporterCount: 2, aiRisk: .medium,
                authorWarnings: 3, authorJoinedAt: now - 20 * day
            ),
            ModerationReport(
                id: 2035, contentKind: .post, authorHandle: "user_runner22", source: "Community feed",
                postedAt: now - 2 * day,
                text: "This coach is a fraud. Do not book him, he just takes your money.",
                hasPhoto: false, reason: "Accusation without evidence", reporterCount: 1, aiRisk: .low,
                authorWarnings: 0, authorJoinedAt: now - 300 * day
            ),
            ModerationReport(
                id: 2034, contentKind: .post, authorHandle: "user_proteinhub", source: "Community feed",
                postedAt: now - 30 * hour,
                text: "Selling protein powder, message me for prices.",
                hasPhoto: true, reason: "Selling without permission", reporterCount: 2, aiRisk: .low,
                authorWarnings: 1, authorJoinedAt: now - 60 * day
            ),
            ModerationReport(
                id: 2031, contentKind: .message, authorHandle: "user_boost77", source: "Group chat",
                postedAt: now - 10 * hour,
                text: "Take two of these tablets before every workout. No doctor needed.",
                hasPhoto: false, reason: "Unsafe health advice", reporterCount: 3, aiRisk: .high,
                authorWarnings: 0, authorJoinedAt: now - 15 * day
            ),
        ]
    }

    static func applications(now: Date) -> [ExpertApplication] {
        let day: TimeInterval = 86_400
        func documents(certificate: String, size: String) -> [SubmittedDocument] {
            [
                SubmittedDocument(title: certificate, detail: "PDF · \(size)", kind: .certificate),
                SubmittedDocument(title: "First Aid / CPR certificate", detail: "PDF · 640 KB · expires 2027", kind: .certificate),
                SubmittedDocument(title: "National ID (CPR)", detail: "Image · identity match", kind: .identity),
            ]
        }
        return [
            ExpertApplication(
                id: "application-reem", name: "Reem A.", kind: .fitnessCoach, appliedAt: now - 2 * day,
                documents: documents(certificate: "Yoga Alliance RYT-200 certificate", size: "1.2 MB"),
                expertID: "expert-reem-a"
            ),
            ExpertApplication(
                id: "application-dana", name: "Dana R.", kind: .nutritionAdvisor, appliedAt: now - 1 * day,
                documents: documents(certificate: "Bachelor of Nutrition degree", size: "2.4 MB"),
                expertID: "expert-dana"
            ),
            ExpertApplication(
                id: "application-omar", name: "Omar T.", kind: .fitnessCoach, appliedAt: now - 1 * day,
                documents: documents(certificate: "NASM Certified Personal Trainer", size: "980 KB"),
                expertID: "expert-omar"
            ),
            ExpertApplication(
                id: "application-salma", name: "Salma N.", kind: .nutritionAdvisor, appliedAt: now - 12 * 3_600,
                documents: documents(certificate: "Registered Dietitian licence", size: "1.8 MB"),
                expertID: "expert-salma"
            ),
            ExpertApplication(
                id: "application-yaser", name: "Yaser H.", kind: .fitnessCoach, appliedAt: now - 6 * 3_600,
                documents: documents(certificate: "ACE Group Fitness Instructor", size: "1.1 MB"),
                expertID: "expert-yaser"
            ),
            ExpertApplication(
                id: "application-mona", name: "Mona F.", kind: .fitnessCoach, appliedAt: now - 3 * 3_600,
                documents: documents(certificate: "Certified Pilates Instructor", size: "1.5 MB"),
                expertID: "expert-mona"
            ),
        ]
    }
}
