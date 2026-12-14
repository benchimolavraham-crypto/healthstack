import Foundation
import UserNotifications

/// A single local notification, two days before a free trial ends, so nobody is charged by
/// surprise. It is scheduled on this iPhone only; nothing is sent anywhere.
///
/// Permission is asked only at the moment a free trial starts. Later refreshes keep the
/// reminder in step with the trial (moved, or removed once the trial is cancelled, expires
/// or converts to a paid subscription) without ever prompting again.
enum TrialReminder {
    static let identifier = "stillwave.trialReminder"
    static let leadTime: TimeInterval = 2 * 24 * 60 * 60
    static let message = "Your Stillwave trial ends in 2 days. Cancel anytime in Settings if it's not for you."

    /// Schedules (or reschedules) the reminder for a trial that ends at `trialEnd`.
    /// With `askPermission` false it only schedules when notifications are already allowed.
    static func schedule(trialEnd: Date, askPermission: Bool) async {
        let fireDate = trialEnd.addingTimeInterval(-leadTime)
        let interval = fireDate.timeIntervalSinceNow
        let center = UNUserNotificationCenter.current()
        guard interval > 60 else {
            // Too close to the end for "2 days" to be true; don't send a misleading reminder.
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
            return
        }

        let settings = await center.notificationSettings()
        var allowed = settings.authorizationStatus == .authorized
            || settings.authorizationStatus == .provisional
            || settings.authorizationStatus == .ephemeral
        if !allowed && askPermission && settings.authorizationStatus == .notDetermined {
            let granted: Bool? = try? await center.requestAuthorization(options: [.alert, .sound])
            allowed = granted ?? false
        }
        guard allowed else { return }

        let content = UNMutableNotificationContent()
        content.title = "Stillwave"
        content.body = message
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        try? await center.add(request)
    }

    /// Removes the reminder, e.g. when the trial was cancelled, expired or became a paid subscription.
    static func cancel() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }
}
