import Foundation
import UserNotifications
import WidgetKit

/// Setzt und entfernt die Parkzeit-Erinnerung. Die Berechtigung wird erst hier gefragt, also erst,
/// wenn der Nutzer wirklich eine Erinnerung setzt.
@MainActor
enum ParkingReminders {
    /// Rückgabe: dürfen Benachrichtigungen kommen? Der Countdown im Widget läuft in jedem Fall.
    @discardableResult
    static func set(_ reminder: ParkingReminder, now: Date = Date()) async -> Bool {
        SharedStore.shared.parkingReminder = reminder
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.parking)
        TripActions.notifyChanged()
        guard !LaunchFlags.isAutomation else { return true }

        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [ParkingAlerts.soonID, ParkingAlerts.endID])
        guard await requestIfNeeded(center) else { return false }

        for alert in ParkingAlerts.schedule(endsAt: reminder.endsAt, now: now) {
            let content = UNMutableNotificationContent()
            let isEnd = alert.id == ParkingAlerts.endID
            content.title = L(isEnd ? "parking.reminder.notify.end.title" : "parking.reminder.notify.soon.title")
            content.body = L(isEnd ? "parking.reminder.notify.end.body" : "parking.reminder.notify.soon.body")
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: max(1, alert.date.timeIntervalSince(now)), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: alert.id, content: content, trigger: trigger))
        }
        return true
    }

    static func clear() {
        guard SharedStore.shared.parkingReminder != nil else { return }
        SharedStore.shared.parkingReminder = nil
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.parking)
        guard !LaunchFlags.isAutomation else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [ParkingAlerts.soonID, ParkingAlerts.endID])
    }

    private static func requestIfNeeded(_ center: UNUserNotificationCenter) async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        case .denied:
            return false
        default:
            return true
        }
    }
}
