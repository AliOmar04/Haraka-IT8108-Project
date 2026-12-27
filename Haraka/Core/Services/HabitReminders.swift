import Foundation
import UserNotifications

/// Daily habit reminders (Screen 6.2). `HabitStore` depends on this protocol, so tests and
/// sample-data runs never ask for notification permission.
protocol HabitReminderScheduling {
    /// Replaces the habit's reminders with its current ones. Returns `false` when the member has
    /// notifications switched off, so the screen can say so.
    func update(for habit: Habit, title: String) async -> Bool
    /// Removes every habit reminder on this phone (signing out).
    func cancelAll() async
}

struct NoHabitReminders: HabitReminderScheduling {
    func update(for habit: Habit, title: String) async -> Bool { true }
    func cancelAll() async {}
}

/// Local notifications that repeat every week, one for each weekday the habit is due.
struct LocalHabitReminders: HabitReminderScheduling {
    private static let prefix = "habit-"

    func update(for habit: Habit, title: String) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let identifiers = HabitMath.everyDay.map { Self.identifier(habit, weekday: $0) }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)

        guard let reminder = habit.reminder, !habit.isPaused, habit.deletedOn == nil else { return true }
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = String(localized: "Time for your habit. Log it in Haraka to keep your streak.")
        content.sound = .default
        for weekday in habit.weekdays {
            let time = DateComponents(hour: reminder.hour, minute: reminder.minute, weekday: weekday)
            try? await center.add(UNNotificationRequest(
                identifier: Self.identifier(habit, weekday: weekday),
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
            ))
        }
        return true
    }

    func cancelAll() async {
        let center = UNUserNotificationCenter.current()
        let ours = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ours)
    }

    private static func identifier(_ habit: Habit, weekday: Int) -> String {
        "\(prefix)\(habit.id.uuidString)-\(weekday)"
    }
}
