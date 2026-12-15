import Foundation
import UserNotifications

/// Dünne Hülle für lokale Benachrichtigungen (Erinnerungs-Apps: MedMinder, Renewal, PetVault …).
/// Rein lokal — kein APNs/Server nötig.
public enum NotificationManager {

    @discardableResult
    public static func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    /// Plant eine wiederkehrende oder einmalige lokale Erinnerung.
    public static func schedule(
        id: String,
        title: String,
        body: String,
        date: DateComponents,
        repeats: Bool = false
    ) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: repeats)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    public static func cancel(id: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    public static func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}
