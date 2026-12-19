import Foundation
import UserNotifications

/// Dünne Anbindung der reinen Planungslogik (`FeedReminder`) an `UNUserNotificationCenter`.
/// Wird nach jedem Füttern/Anlegen/Umzug sowie beim App-Start aufgerufen — Cancel passiert
/// implizit, weil vor dem Neuplanen ALLE `feed.`-IDs entfernt werden.
@MainActor
enum FeedReminderScheduler {

    /// Plant die Erinnerungen für alle aktiven Starter neu.
    /// `enabled == false` (Settings-Toggle) räumt nur auf und plant nichts.
    static func rescheduleAll(starters: [(id: UUID, name: String, lastFedAt: Date, intervalHours: Int)],
                              enabled: Bool,
                              now: Date = .now) async {
        let center = UNUserNotificationCenter.current()

        // Ohne Berechtigung nichts planen (Denied-Fallback: Hinweis in den Einstellungen).
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            break
        default:
            return
        }

        // 1) Alle pending feed.-IDs einsammeln und gezielt entfernen
        //    (NICHT removeAll — falls je andere Notification-Arten dazukommen).
        let pending = await center.pendingNotificationRequests()
        let feedIDs = pending.map(\.identifier).filter { $0.hasPrefix("feed.") }
        if !feedIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: feedIDs)
        }
        guard enabled else { return }

        // 2) Beide Zeitpunkte je Starter planen (90 % freundlich, 120 % dringend).
        let calendar = Calendar.current
        for starter in starters {
            let plan = FeedReminder.plan(lastFedAt: starter.lastFedAt,
                                         intervalHours: starter.intervalHours,
                                         now: now, calendar: calendar)
            if let date = plan.upcoming {
                await add(center: center, id: "feed.upcoming.\(starter.id.uuidString)",
                          titleKey: "notification.upcoming.title",
                          bodyKey: "notification.upcoming.body %@",
                          name: starter.name, date: date, calendar: calendar)
            }
            if let date = plan.overdue {
                await add(center: center, id: "feed.overdue.\(starter.id.uuidString)",
                          titleKey: "notification.overdue.title",
                          bodyKey: "notification.overdue.body %@",
                          name: starter.name, date: date, calendar: calendar)
            }
        }
    }

    private static func add(center: UNUserNotificationCenter, id: String,
                            titleKey: String, bodyKey: String, name: String,
                            date: Date, calendar: Calendar) async {
        let content = UNMutableNotificationContent()
        content.title = NSLocalizedString(titleKey, comment: "")
        content.body = String(format: NSLocalizedString(bodyKey, comment: ""), name)
        content.sound = .default

        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute],
                                                 from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        try? await center.add(request)
    }
}
