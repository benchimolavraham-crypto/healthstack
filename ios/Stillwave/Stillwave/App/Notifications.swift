import Foundation
import UserNotifications

/// Small shared helper for local notifications: permission and scheduling.
/// Everything is scheduled on the device; nothing is sent from a server.
enum Notifications {
    /// Asks for permission the first time; afterwards returns the current answer.
    static func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            do {
                return try await center.requestAuthorization(options: [.alert, .sound])
            } catch {
                return false
            }
        default:
            return false
        }
    }

    /// True when iOS currently lets Stillwave show notifications.
    static func isAuthorized() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        default: return false
        }
    }

    /// Schedules (or replaces) a notification that repeats every day at the given time.
    static func scheduleDaily(id: String, hour: Int, minute: Int, title: String, body: String) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        center.add(request, withCompletionHandler: nil)
    }

    static func cancel(ids: [String]) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }
}

/// The optional daily "time to unwind" reminder.
enum DailyReminder {
    static let enabledKey = "reminder.daily.enabled"
    static let hourKey = "reminder.daily.hour"
    static let minuteKey = "reminder.daily.minute"
    static let defaultHour = 21
    static let defaultMinute = 30
    private static let id = "stillwave.reminder.daily"

    static func schedule(hour: Int, minute: Int) {
        Notifications.scheduleDaily(id: id, hour: hour, minute: minute,
                                    title: "Time to unwind",
                                    body: "A few slow breaths are here whenever you're ready.")
    }

    static func cancel() {
        Notifications.cancel(ids: [id])
    }
}
