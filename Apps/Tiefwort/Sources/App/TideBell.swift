import Foundation
import UserNotifications

/// Tägliche lokale Erinnerung. Die Erlaubnis wird erst nach einer eigenen Erklärung erfragt.
enum TideBell {
    static let requestID = "tiefwort.bell.daily"

    /// Fragt (falls nötig) nach der Erlaubnis und plant die Mitteilung. Rückgabe: erlaubt?
    static func arm(minute: Int) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let current = await center.notificationSettings()
        var allowed = current.authorizationStatus == .authorized || current.authorizationStatus == .provisional
        if current.authorizationStatus == .notDetermined {
            allowed = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        }
        guard allowed else { return false }
        center.removePendingNotificationRequests(withIdentifiers: [requestID])
        let content = UNMutableNotificationContent()
        content.title = Lingo.t("bell.title")
        content.body = Lingo.t("bell.body")
        content.sound = .default
        var when = DateComponents()
        when.hour = minute / 60
        when.minute = minute % 60
        let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: true)
        do {
            try await center.add(UNNotificationRequest(identifier: requestID, content: content, trigger: trigger))
            return true
        } catch {
            return false
        }
    }

    static func disarm() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [requestID])
    }
}
