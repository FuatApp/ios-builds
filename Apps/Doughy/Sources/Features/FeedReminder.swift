import Foundation

/// Berechnet die Erinnerungs-Zeitpunkte aus `lastFedAt` + Intervall:
/// - „Bald hungrig" bei 90 % des Intervalls
/// - „Hungrig!"-Zweitwarnung bei 120 %
/// Ruhezeit 22–8 Uhr wird respektiert: Zeitpunkte darin rutschen auf 8:00 Uhr.
/// Pure Logik (testbar); das Planen übernimmt `FeedReminderScheduler`.
enum FeedReminder {

    struct Plan: Equatable {
        /// 90 %-Erinnerung („bald hungrig") — nil, wenn bereits vorbei.
        var upcoming: Date?
        /// 120 %-Warnung („hungrig!") — nil, wenn bereits vorbei.
        var overdue: Date?
    }

    static let upcomingFraction = 0.9
    static let overdueFraction = 1.2
    /// Ruhezeit: ab dieser Stunde (inkl.) keine Notifications mehr …
    static let quietStartHour = 22
    /// … und ab dieser Stunde wieder erlaubt.
    static let quietEndHour = 8

    /// Beide Zeitpunkte; Vergangenes fällt weg (nie rückwirkend erinnern).
    static func plan(lastFedAt: Date, intervalHours: Int, now: Date,
                     calendar: Calendar) -> Plan {
        let interval = TimeInterval(intervalHours) * 3_600
        let upcoming = shiftedOutOfQuietHours(
            lastFedAt.addingTimeInterval(interval * upcomingFraction), calendar: calendar)
        let overdue = shiftedOutOfQuietHours(
            lastFedAt.addingTimeInterval(interval * overdueFraction), calendar: calendar)
        // Rutschen beide in dieselbe 8:00-Kante, gewinnt die dringlichere Warnung —
        // sonst klingelt es doppelt zur selben Minute.
        let upcomingResolved: Date? = (upcoming == overdue) ? nil : upcoming
        return Plan(upcoming: (upcomingResolved.map { $0 > now } ?? false) ? upcomingResolved : nil,
                    overdue: overdue > now ? overdue : nil)
    }

    /// 22:00–23:59 → 8:00 am Folgetag; 0:00–7:59 → 8:00 am selben Tag.
    static func shiftedOutOfQuietHours(_ date: Date, calendar: Calendar) -> Date {
        let hour = calendar.component(.hour, from: date)
        if hour >= quietEndHour, hour < quietStartHour { return date }

        var day = calendar.startOfDay(for: date)
        if hour >= quietStartHour {
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        }
        return calendar.date(bySettingHour: quietEndHour, minute: 0, second: 0, of: day) ?? date
    }
}
