@preconcurrency import FirebaseFirestore
import Foundation

/// The Live Group Session in Firestore, so every phone in the session sees the same positions,
/// leaderboard and messages in real time.
///
/// Layout in the database (next to what `FirestoreGroupActivityService` already writes):
/// - `groupActivities/{activityID}/participants/{memberID}`: the member's join record, plus, while
///   they are in the session, `name`, `latitude`, `longitude`, `distanceKm`, `isLive` and
///   `updatedAt`. Joining the activity creates the document; this service only adds fields to it.
/// - `groupActivities/{activityID}/liveMessages/{messageID}`: chat messages and SOS alerts.
///
/// Both screens use snapshot listeners, so a change on one phone reaches the others in a moment
/// without anyone refreshing.
final class FirestoreLiveSessionService: LiveSessionService {

    private let database: Firestore
    private let currentMemberID: () -> String
    private let now: () -> Date
    private let timeout: Duration

    /// - Parameters:
    ///   - memberID: the member's id, read each time it is needed (it changes on sign-in).
    ///   - now: the current date (injectable for tests).
    ///   - timeout: how long to wait for the database before giving up. Without it a write with no
    ///     internet waits forever, so an SOS that never left the phone would not show as failed.
    init(
        database: Firestore = .firestore(),
        memberID: @escaping () -> String,
        now: @escaping () -> Date = { .now },
        timeout: Duration = .seconds(8)
    ) {
        self.database = database
        self.currentMemberID = memberID
        self.now = now
        self.timeout = timeout
    }

    var memberID: String { currentMemberID() }

    private func participantsCollection(_ activity: GroupActivity) -> CollectionReference {
        database.collection("groupActivities").document(activity.id).collection("participants")
    }

    private func messagesCollection(_ activity: GroupActivity) -> CollectionReference {
        database.collection("groupActivities").document(activity.id).collection("liveMessages")
    }

    // MARK: LiveSessionService

    func participants(in activity: GroupActivity) -> AsyncStream<[LiveParticipant]> {
        let query = participantsCollection(activity).whereField("isLive", isEqualTo: true)
        return AsyncStream { continuation in
            let listener = query.addSnapshotListener { [now] snapshot, _ in
                guard let snapshot else { return }
                let cutoff = now().addingTimeInterval(-LiveSessionMath.staleAfter)
                let people = snapshot.documents.compactMap { document -> LiveParticipant? in
                    // A phone that went quiet (app closed, no signal) drops off the map.
                    guard (document.get("updatedAt") as? Timestamp)?.dateValue() ?? .distantPast >= cutoff else {
                        return nil
                    }
                    return Self.participant(from: document)
                }
                continuation.yield(people)
            }
            continuation.onTermination = { _ in listener.remove() }
        }
    }

    func messages(in activity: GroupActivity) -> AsyncStream<[LiveMessage]> {
        let query = messagesCollection(activity).order(by: "sentAt", descending: true).limit(to: 50)
        return AsyncStream { continuation in
            let listener = query.addSnapshotListener { snapshot, _ in
                guard let snapshot else { return }
                // Newest first from the database, oldest first for the screen.
                continuation.yield(snapshot.documents.compactMap(Self.message(from:)).reversed())
            }
            continuation.onTermination = { _ in listener.remove() }
        }
    }

    func share(_ me: LiveParticipant, in activity: GroupActivity) async throws {
        var data: [String: Any] = [
            "memberID": me.id,
            "name": me.name,
            "distanceKm": me.distanceKm,
            "isLive": true,
            "updatedAt": Timestamp(date: now()),
        ]
        // Without a position the old one is removed, so nobody is shown where they no longer are.
        data["latitude"] = me.position?.latitude ?? FieldValue.delete()
        data["longitude"] = me.position?.longitude ?? FieldValue.delete()
        // `merge` adds these fields to the join record instead of replacing it.
        let document = participantsCollection(activity).document(me.id)
        try await withDeadline(timeout) { [data] in try await document.setData(data, merge: true) }
    }

    func stopSharing(in activity: GroupActivity) async throws {
        let document = participantsCollection(activity).document(memberID)
        // The last position is removed too: it is only shared while the session runs.
        let data: [String: Any] = ["isLive": false, "latitude": FieldValue.delete(), "longitude": FieldValue.delete()]
        try await withDeadline(timeout) { [data] in try await document.setData(data, merge: true) }
    }

    func send(_ message: LiveMessage, in activity: GroupActivity) async throws {
        // An SOS isn't checked: a suspended member who is hurt still needs help.
        if message.kind == .chat, await FirebaseAdminService.isSanctioned(message.authorID) {
            throw LiveSessionError.suspended
        }
        var data: [String: Any] = [
            "authorID": message.authorID,
            "authorName": message.authorName,
            "text": message.text,
            "sentAt": Timestamp(date: message.sentAt),
            "kind": message.kind.rawValue,
        ]
        if let location = message.location {
            data["latitude"] = location.latitude
            data["longitude"] = location.longitude
        }
        let document = messagesCollection(activity).document(message.id)
        try await withDeadline(timeout) { [data] in try await document.setData(data) }
    }

    // MARK: Reading documents

    private nonisolated static func participant(from document: QueryDocumentSnapshot) -> LiveParticipant? {
        guard let name = document.get("name") as? String else { return nil }
        var position: GeoPoint?
        if let latitude = document.get("latitude") as? Double, let longitude = document.get("longitude") as? Double {
            position = GeoPoint(latitude: latitude, longitude: longitude)
        }
        return LiveParticipant(
            id: document.documentID,
            name: name,
            position: position,
            distanceKm: document.get("distanceKm") as? Double ?? 0
        )
    }

    private nonisolated static func message(from document: QueryDocumentSnapshot) -> LiveMessage? {
        guard let authorID = document.get("authorID") as? String,
              let authorName = document.get("authorName") as? String,
              let text = document.get("text") as? String,
              let sentAt = (document.get("sentAt") as? Timestamp)?.dateValue() else { return nil }
        var location: GeoPoint?
        if let latitude = document.get("latitude") as? Double, let longitude = document.get("longitude") as? Double {
            location = GeoPoint(latitude: latitude, longitude: longitude)
        }
        return LiveMessage(
            id: document.documentID,
            authorID: authorID,
            authorName: authorName,
            text: text,
            sentAt: sentAt,
            kind: LiveMessage.Kind(rawValue: document.get("kind") as? String ?? "") ?? .chat,
            location: location
        )
    }
}
