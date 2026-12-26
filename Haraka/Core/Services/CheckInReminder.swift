import Foundation
import UserNotifications

/// The daily check-in notification of Haraka AI (Screen 2.3). `HarakaAIStore` depends on this
/// protocol, so tests and sample-data runs never ask for notification permission.
protocol CheckInReminding {
    /// Turns the evening notification on. Returns false when notifications aren't allowed.
    func turnOn() async -> Bool
    func turnOff()
}

/// Does nothing and always succeeds.
struct NoCheckInReminder: CheckInReminding {
    func turnOn() async -> Bool { true }
    func turnOff() {}
}

/// A local notification every evening at 8 PM. Asks for permission the first time it is turned on.
struct LocalCheckInReminder: CheckInReminding {
    static let hour = 20
    private static let identifier = "haraka-ai-check-in"

    func turnOn() async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }

        // Nothing personal in the text, because it shows on the lock screen.
        let content = UNMutableNotificationContent()
        content.title = String(localized: "How was your day?")
        content.body = String(localized: "Take a minute to check in with Haraka AI.")
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: Self.identifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: Self.hour, minute: 0), repeats: true)
        )
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    func turnOff() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.identifier])
    }
}
