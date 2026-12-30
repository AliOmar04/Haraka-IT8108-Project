import Foundation

/// Loads and changes friend challenges. `ChallengeStore` depends on this protocol, so the
/// in-memory mock can later be replaced by a Firestore-backed service, whose snapshot listener
/// would feed `liveUpdates(for:)`.
protocol ChallengeService {
    /// The signed-in member, as other members see them.
    var member: Friend { get }

    /// Every challenge the member is in or invited to.
    func challenges() async throws -> [Challenge]
    func friends() async throws -> [Friend]
    func friendGroups() async throws -> [FriendGroup]

    /// Creates a challenge starting today and invites the chosen friends.
    func create(_ draft: ChallengeDraft) async throws -> Challenge

    /// Accepts an invitation. Returns the updated challenge.
    func accept(_ challengeID: Challenge.ID) async throws -> Challenge

    func decline(_ challengeID: Challenge.ID) async throws

    /// Takes the member, who has accepted, out of a challenge. It goes on for the others.
    func leave(_ challengeID: Challenge.ID) async throws

    /// Ends a challenge for everyone. Only its host may.
    func cancel(_ challengeID: Challenge.ID) async throws

    /// Replaces the member's daily scores, e.g. after they save a workout.
    func record(_ dailyScores: [Int], for challengeID: Challenge.ID) async throws -> Challenge

    /// Sends an encouraging reaction to everyone in the challenge.
    func sendCheer(to challengeID: Challenge.ID) async throws

    /// New versions of a challenge as scores change, until the caller stops listening.
    /// `nil` means the host cancelled it.
    func liveUpdates(for challengeID: Challenge.ID) -> AsyncStream<Challenge?>
}

enum ChallengeError: Error, Equatable {
    case notFound
    case invalidDraft
    /// Only the host may cancel, and the host can't leave.
    case notAllowed
}
