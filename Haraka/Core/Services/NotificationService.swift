import Foundation

/// Data for the notifications list. `NotificationStore` depends on this protocol, so the
/// sample-data mock can later be replaced by Firebase without changing the screens.
protocol NotificationService {
    func notifications() async throws -> [AppNotification]
    func markRead(_ ids: Set<AppNotification.ID>) async throws
    func delete(_ id: AppNotification.ID) async throws
    /// The list each time it changes in the database, or nil when nothing is live (sample data).
    func updates() -> AsyncStream<[AppNotification]>?
}

extension NotificationService {
    func updates() -> AsyncStream<[AppNotification]>? { nil }
}

/// In-memory notifications with a few samples that match what other features send.
final class MockNotificationService: NotificationService {
    private var stored: [AppNotification]

    /// - Parameter now: the reference date for the sample notifications (injectable for tests).
    init(now: Date = .now) {
        func ago(_ hours: Double) -> Date { now.addingTimeInterval(-hours * 3600) }
        stored = [
            AppNotification(kind: .coachFeedback, title: "Coach Lina reviewed your workout", message: "Great depth on your squats. Open Coach Feedback to read her notes.", date: ago(2)),
            AppNotification(kind: .booking, title: "Session confirmed", message: "Your session with Coach Jassim is confirmed for tomorrow at 5:00 PM.", date: ago(5)),
            AppNotification(kind: .reminder, title: "Session reminder", message: "Your session with Dana M. starts in 1 hour.", date: ago(26), isRead: true),
            AppNotification(kind: .challenge, title: "You moved up to 2nd place", message: "Maryam passed you in the 10K steps weekend challenge.", date: ago(30), isRead: true),
            AppNotification(kind: .community, title: "New comment on your post", message: "Hassan commented: \"Nice work, keep it up!\"", date: ago(50), isRead: true),
            AppNotification(kind: .moderation, title: "A post of yours was removed", message: "We removed your content because it gave misleading health advice.", date: ago(80), isRead: true),
        ]
    }

    func notifications() async throws -> [AppNotification] { stored }

    func markRead(_ ids: Set<AppNotification.ID>) async throws {
        for index in stored.indices where ids.contains(stored[index].id) { stored[index].isRead = true }
    }

    func delete(_ id: AppNotification.ID) async throws {
        stored.removeAll { $0.id == id }
    }
}
