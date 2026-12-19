import Foundation
import UserNotifications

/// Reminds the member shortly before a confirmed expert session (Feature 14).
/// `ExpertStore` depends on this protocol, so tests and sample-data runs can use a version that
/// does nothing instead of asking for notification permission.
protocol SessionReminderScheduling {
    /// Schedules a reminder for a session the expert accepted.
    func schedule(for booking: Booking, expertName: String) async

    /// Removes the reminder of a session that was cancelled, declined or moved.
    func cancel(_ bookingID: Booking.ID) async
}

/// Does nothing. The default, so no screen or test asks for notification permission by accident.
struct NoSessionReminders: SessionReminderScheduling {
    func schedule(for booking: Booking, expertName: String) async {}
    func cancel(_ bookingID: Booking.ID) async {}
}

/// Local notifications one hour before a session. Asks for permission the first time a session is accepted.
struct LocalSessionReminders: SessionReminderScheduling {
    /// How long before the start the reminder arrives.
    static let leadTime: TimeInterval = 60 * 60

    func schedule(for booking: Booking, expertName: String) async {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }

        let interval = booking.start.timeIntervalSinceNow - Self.leadTime
        guard interval > 1 else { return }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "Session reminder")
        content.body = String(localized: "Your session with \(expertName) starts in 1 hour.")
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: Self.identifier(for: booking.id),
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        )
        try? await center.add(request)
    }

    func cancel(_ bookingID: Booking.ID) async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.identifier(for: bookingID)])
    }

    private static func identifier(for id: Booking.ID) -> String { "expert-session-\(id.uuidString)" }
}
