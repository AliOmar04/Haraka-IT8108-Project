@preconcurrency import FirebaseFirestore
import Foundation

/// Loads and saves which badges the member earned, and when. XP isn't saved: it is counted from
/// the member's activity (`XPMath`).
protocol AchievementService {
    func earnedBadges() async throws -> [Badge: Date]
    func save(_ earned: [Badge: Date]) async throws
}

/// In-memory badges. The sample member already has five.
final class MockAchievementService: AchievementService {
    private var earned: [Badge: Date]

    init(earned: [Badge: Date] = MockAchievementService.sample) {
        self.earned = earned
    }

    func earnedBadges() async throws -> [Badge: Date] { earned }
    func save(_ earned: [Badge: Date]) async throws { self.earned = earned }

    static var sample: [Badge: Date] {
        let daysAgo: [Badge: Double] = [.teamPlayer: 60, .firstRun: 45, .recordBreaker: 30, .challengeWin: 9, .weekStreak: 5]
        return daysAgo.mapValues { Date.now.addingTimeInterval(-$0 * 86_400) }
    }
}

/// The badges in Firestore: `members/{memberID}/achievements/badges`, one date per badge.
final class FirestoreAchievementService: AchievementService {
    private let database: Firestore
    private let memberID: () -> String
    private let timeout: Duration

    init(database: Firestore = .firestore(), memberID: @escaping () -> String, timeout: Duration = .seconds(10)) {
        self.database = database
        self.memberID = memberID
        self.timeout = timeout
    }

    private var document: DocumentReference {
        database.collection("members").document(memberID()).collection("achievements").document("badges")
    }

    func earnedBadges() async throws -> [Badge: Date] {
        let document = document
        return try await withDeadline(timeout) {
            let fields = try await document.getDocument().data() ?? [:]
            return fields.reduce(into: [:]) { earned, field in
                if let badge = Badge(rawValue: field.key), let date = field.value as? Timestamp {
                    earned[badge] = date.dateValue()
                }
            }
        }
    }

    /// Merged, so a badge earned on another phone in the meantime is kept.
    func save(_ earned: [Badge: Date]) async throws {
        let document = document
        let data = Dictionary(uniqueKeysWithValues: earned.map { ($0.key.rawValue, Timestamp(date: $0.value)) })
        try await withDeadline(timeout) { [data] in try await document.setData(data, merge: true) }
    }
}
