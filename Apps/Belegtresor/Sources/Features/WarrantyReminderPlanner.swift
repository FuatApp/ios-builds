import Foundation

/// Ein berechneter Erinnerungstermin (rein, ohne System-Anbindung).
struct PlannedReminder: Equatable {
    let notificationID: String   // "warranty.<uuid>.30" | "warranty.<uuid>.7"
    let fireDate: Date           // 10:00 Ortszeit
    let daysBefore: Int          // 30 | 7
    let itemName: String
    let warrantyEnd: Date
}

/// Reine Planungslogik für die Garantie-Erinnerungen. iOS erlaubt max. 64 pending
/// Local Notifications pro App — deshalb wird NIE inkrementell geplant, sondern der komplette
/// Bestand berechnet, aufsteigend sortiert und auf die 60 frühesten Termine gekürzt.
/// Nach jedem App-Start rücken so automatisch die nächsten Termine nach.
enum WarrantyReminderPlanner {
    /// Puffer unter dem iOS-Limit von 64.
    static let maxScheduled = 60

    /// Erinnerungen: 30 und 7 Tage vor Garantieende, jeweils 10:00 Uhr Ortszeit.
    static let reminderDaysBefore = [30, 7]

    /// Alle zukünftigen Erinnerungstermine aller Items berechnen, aufsteigend nach fireDate
    /// sortieren (Tie-Break: notificationID, damit deterministisch) und auf die ersten 60 kürzen.
    static func plan(items: [PurchaseItem], now: Date, calendar: Calendar) -> [PlannedReminder] {
        var reminders: [PlannedReminder] = []

        for item in items {
            // Ohne Garantie oder bereits abgelaufen: keine Erinnerungen.
            guard item.totalWarrantyMonths > 0 else { continue }
            let end = item.warrantyEnd(calendar: calendar)
            guard WarrantyMath.status(end: end, now: now, calendar: calendar) != .expired else { continue }

            for daysBefore in reminderDaysBefore {
                guard
                    let reminderDay = calendar.date(byAdding: .day, value: -daysBefore,
                                                    to: calendar.startOfDay(for: end)),
                    let fireDate = calendar.date(bySettingHour: 10, minute: 0, second: 0,
                                                 of: reminderDay)
                else { continue }

                // Termine in der Vergangenheit (relativ zu now) werden nicht geplant.
                guard fireDate > now else { continue }

                reminders.append(PlannedReminder(
                    notificationID: "warranty.\(item.id.uuidString).\(daysBefore)",
                    fireDate: fireDate,
                    daysBefore: daysBefore,
                    itemName: item.name,
                    warrantyEnd: end
                ))
            }
        }

        let sorted = reminders.sorted { lhs, rhs in
            if lhs.fireDate != rhs.fireDate { return lhs.fireDate < rhs.fireDate }
            return lhs.notificationID < rhs.notificationID
        }
        return Array(sorted.prefix(maxScheduled))
    }
}
