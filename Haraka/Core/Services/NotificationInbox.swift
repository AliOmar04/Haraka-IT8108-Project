@preconcurrency import FirebaseFirestore
import FirebaseAuth
import Foundation
import UserNotifications

/// Who a notification is for.
enum NotificationRecipient: Hashable, Sendable {
    /// One account (its Firebase user id): a member, coach, advisor or admin.
    case account(String)
    /// Whoever is signed in as this expert (Feature 14). Coach and advisor accounts read it.
    case expert(Expert.ID)
    /// Every admin (Feature 15), for example a new report.
    case admins

    /// The inbox document under `inboxes/`.
    var inboxID: String {
        switch self {
        case .account(let id): id
        case .expert(let id): id
        case .admins: "admins"
        }
    }
}

/// Sends a notification to someone else's inbox, for example the expert when a member books.
protocol NotificationSending {
    func send(_ notification: AppNotification, to recipient: NotificationRecipient) async
}

/// Sends nothing. Used by sample data, where there is nobody else to tell.
struct NoNotificationSending: NotificationSending {
    func send(_ notification: AppNotification, to recipient: NotificationRecipient) async {}
}

/// Writes notifications to Firestore: `inboxes/{inboxID}/items/{id}`, one document per notification
/// (`kind`, `title`, `message`, `date`, `isRead`). The recipient's phone listens to its inbox
/// (`FirestoreNotificationService`) and shows a banner; with push set up, the Cloud Function in
/// `functions/` also sends it as a push notification (see `docs/PushNotifications.md`).
struct FirestoreNotificationSender: NotificationSending {
    func send(_ notification: AppNotification, to recipient: NotificationRecipient) async {
        // Only a signed-in account may write (Firestore rules). Telling someone is best-effort: a
        // booking is saved even if its notification can't be.
        guard Auth.auth().currentUser != nil, !recipient.inboxID.isEmpty,
              let fields = try? Firestore.Encoder().encode(notification) else { return }
        let reference = Firestore.firestore().collection("inboxes").document(recipient.inboxID)
            .collection("items").document(notification.id.uuidString)
        _ = try? await withDeadline(FirebaseSessionService.timeout) { try await reference.setData(fields) }
    }
}

/// The notifications list of the signed-in account, from its Firestore inboxes: its own, the expert's
/// when a coach or advisor is signed in, and the admins' for an admin. Falls back to the sample list
/// when nobody is signed in with Firebase (the Debug role picker).
final class FirestoreNotificationService: NotificationService {
    private let sample = MockNotificationService()
    private let inboxIDs: () -> [String]
    /// Where each shown notification is saved, so marking it read or deleting it changes the right document.
    private var references: [AppNotification.ID: DocumentReference] = [:]

    private var isSignedIn: Bool { Auth.auth().currentUser != nil }
    private static let limit = 50

    /// - Parameter inboxIDs: the inboxes the signed-in account reads, read each time they are needed.
    init(inboxIDs: @escaping () -> [String]) {
        self.inboxIDs = inboxIDs
    }

    private func items(_ inboxID: String) -> Query {
        Firestore.firestore().collection("inboxes").document(inboxID).collection("items")
            .order(by: "date", descending: true).limit(to: Self.limit)
    }

    func notifications() async throws -> [AppNotification] {
        guard isSignedIn else { return try await sample.notifications() }
        var result: [AppNotification] = []
        for inboxID in inboxIDs() where !inboxID.isEmpty {
            let snapshot = try await withDeadline(FirebaseSessionService.timeout) {
                try await self.items(inboxID).getDocuments()
            }
            result += remember(snapshot.documents)
        }
        return result
    }

    func updates() -> AsyncStream<[AppNotification]>? {
        guard isSignedIn else { return nil }
        let queries = inboxIDs().filter { !$0.isEmpty }.map(items)
        return AsyncStream { continuation in
            // Each inbox has its own listener; the list is all of them together.
            var latest: [[AppNotification]?] = Array(repeating: nil, count: queries.count)
            let listeners = queries.enumerated().map { index, query in
                query.addSnapshotListener { [weak self] snapshot, _ in
                    guard let self, let snapshot else { return }
                    latest[index] = self.remember(snapshot.documents)
                    // Wait until every inbox has answered once, so the first list is complete.
                    guard latest.allSatisfy({ $0 != nil }) else { return }
                    continuation.yield(latest.compactMap { $0 }.flatMap { $0 })
                }
            }
            continuation.onTermination = { _ in listeners.forEach { $0.remove() } }
        }
    }

    func markRead(_ ids: Set<AppNotification.ID>) async throws {
        guard isSignedIn else { return try await sample.markRead(ids) }
        let batch = Firestore.firestore().batch()
        for id in ids { if let reference = references[id] { batch.updateData(["isRead": true], forDocument: reference) } }
        try await withDeadline(FirebaseSessionService.timeout) { try await batch.commit() }
    }

    func delete(_ id: AppNotification.ID) async throws {
        guard isSignedIn else { return try await sample.delete(id) }
        guard let reference = references[id] else { return }
        try await withDeadline(FirebaseSessionService.timeout) { try await reference.delete() }
    }

    private func remember(_ documents: [QueryDocumentSnapshot]) -> [AppNotification] {
        documents.compactMap { document in
            guard let item = try? document.data(as: AppNotification.self) else { return nil }
            references[item.id] = document.reference
            return item
        }
    }
}

/// Shows a notification as a system banner, the way a push notification looks.
protocol NotificationBannerShowing {
    /// Asks for permission once, when a real account signs in.
    func prepare() async
    func show(_ notification: AppNotification) async
}

/// Shows nothing. Sample-data runs (UI tests) must not ask for notification permission.
struct NoNotificationBanners: NotificationBannerShowing {
    func prepare() async {}
    func show(_ notification: AppNotification) async {}
}

/// A local notification delivered straight away. `NotificationBannerDelegate` lets it appear while the
/// app is open, too.
struct LocalNotificationBanners: NotificationBannerShowing {
    func prepare() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    func show(_ notification: AppNotification) async {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.message
        content.sound = .default
        let request = UNNotificationRequest(identifier: "inbox-\(notification.id.uuidString)", content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }
}

/// Lets notifications appear as banners while the app is in front. Without it iOS only shows them
/// when the app is in the background.
final class NotificationBannerDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationBannerDelegate()

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // While the app is open its inbox listener already shows a banner, so a push of the same
        // notification only goes to Notification Centre. Both use the id `inbox-{id}`, so they never pile up.
        if notification.request.trigger is UNPushNotificationTrigger { return [.list] }
        return [.banner, .list, .sound]
    }
}
