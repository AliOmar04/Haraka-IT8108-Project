@preconcurrency import FirebaseFirestore
import Foundation

/// Friends and friend requests stored in Firestore, so a request reaches the other phone as it is
/// sent and both members see the answer.
///
/// Layout in the database: `friendships/{idA_idB}`, one document per pair (`Friendship`), with the
/// two ids in alphabetical order. `firestore.rules` lets only those two members read it, only the
/// one who received the request accept it, and either of them delete it.
final class FirestoreFriendService: FriendService {

    private let database: Firestore
    private let memberIDProvider: () -> String
    private let memberNameProvider: () -> String
    private let now: () -> Date
    private let timeout: Duration

    /// - Parameters:
    ///   - memberID: the member's id, read each time it is needed (it changes on sign-in).
    ///   - memberName: the member's name, as the other member sees it on the request.
    ///   - timeout: how long to wait for the database before giving up (e.g. no internet).
    init(
        database: Firestore = .firestore(),
        memberID: @escaping () -> String,
        memberName: @escaping () -> String,
        now: @escaping () -> Date = { .now },
        timeout: Duration = .seconds(10)
    ) {
        self.database = database
        self.memberIDProvider = memberID
        self.memberNameProvider = memberName
        self.now = now
        self.timeout = timeout
    }

    var memberID: String { memberIDProvider() }

    private var collection: CollectionReference { database.collection("friendships") }
    private var myFriendships: Query { collection.whereField("memberIDs", arrayContains: memberID) }

    // MARK: FriendService

    func friendships() -> AsyncStream<[Friendship]> {
        let query = myFriendships
        return AsyncStream { continuation in
            let listener = query.addSnapshotListener { snapshot, _ in
                guard let snapshot else {
                    // Refused or broken: a listener gives nothing more after an error.
                    continuation.finish()
                    return
                }
                // A document that doesn't match the model (e.g. edited by hand) is skipped, not fatal.
                continuation.yield(snapshot.documents.compactMap { try? $0.data(as: Friendship.self) })
            }
            continuation.onTermination = { _ in listener.remove() }
        }
    }

    func searchMembers(_ term: String) async throws -> [ChatPerson] {
        let users = database.collection("users")
        let member = memberID
        return try await withDeadline(timeout) {
            // Coaches and advisors have no Community tab, so they couldn't answer a request.
            try await MemberDirectory.search(term, in: users, excluding: member).filter { $0.role == .member }
        }
    }

    func sendRequest(to person: ChatPerson) async throws {
        let me = ChatPerson(id: memberID, name: memberNameProvider(), role: .member)
        guard person.id != me.id else { throw FriendError.notAllowed }
        if await FirebaseAdminService.isSanctioned(me.id) { throw FriendError.suspended }

        let request = Friendship(from: me, to: person, createdAt: now())
        let fields = try Firestore.Encoder().encode(request)
        let reference = collection.document(request.id)

        try await withDeadline(timeout) { [database] in
            _ = try await database.runTransaction { transaction, errorPointer -> Any? in
                do {
                    let snapshot = try transaction.getDocument(reference)
                    if snapshot.exists {
                        // They asked first, so adding them back accepts it. Otherwise it is
                        // already sent or already accepted, and nothing changes.
                        if snapshot.get("requesterID") as? String != me.id,
                           snapshot.get("status") as? String == Friendship.Status.pending.rawValue {
                            transaction.updateData(["status": Friendship.Status.accepted.rawValue], forDocument: reference)
                        }
                    } else {
                        transaction.setData(fields, forDocument: reference)
                    }
                } catch {
                    errorPointer?.pointee = error as NSError
                }
                return nil
            }
        }
    }

    func accept(_ friendshipID: Friendship.ID) async throws {
        let reference = collection.document(friendshipID)
        try await withDeadline(timeout) {
            // The request may have been withdrawn since it was shown.
            guard try await reference.getDocument().exists else { throw FriendError.notFound }
        }
        try await queued { try await reference.updateData(["status": Friendship.Status.accepted.rawValue]) }
    }

    func remove(_ friendshipID: Friendship.ID) async throws {
        let reference = collection.document(friendshipID)
        // Already removed by the other member: nothing left to do.
        guard try await withDeadline(timeout, { try await reference.getDocument().exists }) else { return }
        try await queued { try await reference.delete() }
    }

    /// Runs a write and waits for the server. No answer in time isn't a failure: Firestore keeps the
    /// write, already shows it, and delivers it when the connection is back.
    private func queued(_ write: @escaping () async throws -> Void) async throws {
        do {
            try await withDeadline(timeout, write)
        } catch is DeadlineError {
            return
        }
    }

    // MARK: For the community and the challenges

    /// The member's friends right now (accepted requests only).
    func friends() async throws -> [ChatPerson] {
        let member = memberID
        let query = myFriendships
        return try await withDeadline(timeout) {
            do {
                return try await query.getDocuments().documents
                    .compactMap { try? $0.data(as: Friendship.self) }
                    .filter { $0.status == .accepted }
                    .compactMap { $0.friend(of: member) }
                    .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            } catch where error.isFirestoreRefusal {
                return []
            }
        }
    }
}

extension Error {
    /// The database rules refused this. The feed and the challenges still open without the part
    /// that was refused, for example while new rules are not published yet.
    var isFirestoreRefusal: Bool {
        let error = self as NSError
        return error.domain == FirestoreErrorDomain && error.code == FirestoreErrorCode.permissionDenied.rawValue
    }
}
