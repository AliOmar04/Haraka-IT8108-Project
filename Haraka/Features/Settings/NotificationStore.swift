import Foundation
import Observation

/// The notifications list behind the bell. Created once in `HarakaApp` and injected with
/// `.environment(_:)`, so the bell's unread badge and the list always agree.
@Observable
final class NotificationStore {
    /// Newest first.
    private(set) var notifications: [AppNotification] = []
    private(set) var hasLoaded = false
    private(set) var didFailToLoad = false

    @ObservationIgnored private let service: any NotificationService
    @ObservationIgnored private let banners: any NotificationBannerShowing

    /// - Parameter banners: shows a notification that arrives while the app runs as a system banner.
    init(service: any NotificationService = MockNotificationService(), banners: any NotificationBannerShowing = NoNotificationBanners()) {
        self.service = service
        self.banners = banners
    }

    /// Follows the inbox while an account is signed in. A notification that arrives (a booking request,
    /// an expert's answer, a new report for admins) joins the list and shows as a banner, also when
    /// the app is in the background. Notifications that were already there when it starts get no banner.
    func listen() async {
        guard let updates = service.updates() else { return }
        await banners.prepare()
        var known: Set<AppNotification.ID>?
        for await items in updates {
            let sorted = items.sorted { $0.date > $1.date }
            if let known {
                for item in sorted where !item.isRead && !known.contains(item.id) {
                    await banners.show(item)
                }
            }
            known = Set(sorted.map(\.id))
            notifications = sorted
            didFailToLoad = false
            hasLoaded = true
        }
    }

    func load() async {
        do {
            notifications = try await service.notifications().sorted { $0.date > $1.date }
            didFailToLoad = false
        } catch {
            didFailToLoad = true
        }
        hasLoaded = true
    }

    /// How many notifications the member hasn't opened. Shown on the bell.
    var unreadCount: Int { notifications.filter { !$0.isRead }.count }

    /// Marks one notification as read. Does nothing if it is already read or no longer exists.
    func markRead(_ id: AppNotification.ID) async throws {
        guard let index = notifications.firstIndex(where: { $0.id == id }), !notifications[index].isRead else { return }
        try await service.markRead([id])
        notifications[index].isRead = true
    }

    func markAllRead() async throws {
        let unread = Set(notifications.filter { !$0.isRead }.map(\.id))
        guard !unread.isEmpty else { return }
        try await service.markRead(unread)
        for index in notifications.indices { notifications[index].isRead = true }
    }

    func delete(_ id: AppNotification.ID) async throws {
        try await service.delete(id)
        notifications.removeAll { $0.id == id }
    }

    /// Adds a notification from another feature (for example a confirmed booking). It goes to the top, unread.
    func post(kind: NotificationKind, title: String, message: String, date: Date = .now) {
        notifications.insert(AppNotification(kind: kind, title: title, message: message, date: date), at: 0)
    }
}
