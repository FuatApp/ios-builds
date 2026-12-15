import Foundation
import UserNotifications

/// Dünne Anbindung der reinen Planungslogik an `UNUserNotificationCenter`.
/// Wird bei App-Start/aktiv-Werden sowie nach jedem Anlegen/Bearbeiten/Löschen aufgerufen —
/// Cancel passiert implizit, weil vor dem Neuplanen ALLE `warranty.`-IDs entfernt werden.
@MainActor
enum NotificationScheduler {

    static func rescheduleAll(items: [PurchaseItem], now: Date = .now) async {
        let center = UNUserNotificationCenter.current()

        // Ohne Berechtigung nichts planen (Denied-Fallback ist der Banner im Tresor-Tab).
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            break
        default:
            return
        }

        // 1) Alle pending warranty.-IDs einsammeln und gezielt entfernen
        //    (NICHT removeAll — falls je andere Notification-Arten dazukommen).
        let pending = await center.pendingNotificationRequests()
        let warrantyIDs = pending.map(\.identifier).filter { $0.hasPrefix("warranty.") }
        if !warrantyIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: warrantyIDs)
        }

        // 2) Kompletten Bestand neu berechnen (max. 60, siehe Planner) und planen.
        let calendar = Calendar.current
        let planned = WarrantyReminderPlanner.plan(items: items, now: now, calendar: calendar)

        for reminder in planned {
            let content = UNMutableNotificationContent()
            content.title = String(localized: "notification.title")
            let endText = reminder.warrantyEnd.formatted(date: .abbreviated, time: .omitted)
            let bodyKey = reminder.daysBefore == 30 ? "notification.body.30" : "notification.body.7"
            content.body = String(format: NSLocalizedString(bodyKey, comment: ""),
                                  reminder.itemName, endText)
            content.sound = .default

            var components = calendar.dateComponents([.year, .month, .day], from: reminder.fireDate)
            components.hour = 10
            components.minute = 0
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(identifier: reminder.notificationID,
                                                content: content, trigger: trigger)
            try? await center.add(request)
        }
    }
}
