import Foundation

// Parkscheibe/Parkuhr: reine Rechnung + Speicher. Mitglied von App und Widget.

/// Laufende Parkzeit-Erinnerung. Gilt, bis der nächste Parkplatz gesichert oder sie entfernt wird.
struct ParkingReminder: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable {
        case disc   // Parkscheibe
        case meter  // Parkuhr/Parkschein
    }

    var kind: Kind
    var endsAt: Date
    /// Nur Parkscheibe: die Zeit, auf die die Scheibe gestellt wird.
    var discTime: Date?

    func remaining(at now: Date) -> TimeInterval { max(0, endsAt.timeIntervalSince(now)) }
    func isExpired(at now: Date) -> Bool { now >= endsAt }
}

/// Parkscheibe nach § 13 Abs. 2 StVO: einzustellen „auf den Strich der halben Stunde, die dem
/// Zeitpunkt des Anhaltens folgt". Dem Wortlaut nach folgt einer Ankunft um genau 10:30 erst 11:00.
///
/// Gerechnet wird in absoluter Zeit ab der Wanduhr-Minute. Dadurch stimmt es auch an den
/// Umstellungstagen: 01:50 MEZ am Tag der Sommerzeit-Umstellung führt zu 03:00 MESZ (zehn echte
/// Minuten später), und die erlaubte Parkdauer läuft in echter Zeit weiter.
enum ParkingDisc {
    static let slot = 1_800 // Sekunden

    static func discTime(arrival: Date, calendar: Calendar = .current) -> Date {
        // Auf ganze Sekunden abschneiden: 10:29:59,7 bleibt vor dem 10:30-Strich.
        let whole = Date(timeIntervalSinceReferenceDate: arrival.timeIntervalSinceReferenceDate.rounded(.down))
        let parts = calendar.dateComponents([.minute, .second], from: whole)
        let intoSlot = ((parts.minute ?? 0) % 30) * 60 + (parts.second ?? 0)
        return whole.addingTimeInterval(TimeInterval(slot - intoSlot))
    }

    static func endTime(arrival: Date, allowedMinutes: Int, calendar: Calendar = .current) -> Date {
        discTime(arrival: arrival, calendar: calendar).addingTimeInterval(TimeInterval(allowedMinutes * 60))
    }

    /// Übliche Höchstparkdauern auf Schildern.
    static let allowedChoices = [30, 60, 90, 120, 180, 240]
}

/// Wann die lokale Benachrichtigung kommt: 10 Minuten vorher (wenn das noch in der Zukunft liegt) und zum Ende.
enum ParkingAlerts {
    static let lead: TimeInterval = 600
    static let soonID = "parking.reminder.soon"
    static let endID = "parking.reminder.end"

    static func schedule(endsAt: Date, now: Date) -> [(id: String, date: Date)] {
        var result: [(id: String, date: Date)] = []
        let soon = endsAt.addingTimeInterval(-lead)
        if soon > now { result.append((soonID, soon)) }
        if endsAt > now { result.append((endID, endsAt)) }
        return result
    }
}

extension SharedStore {
    private static let parkingReminderKey = "parkingReminder"

    var parkingReminder: ParkingReminder? {
        get {
            guard let data = defaults.data(forKey: Self.parkingReminderKey) else { return nil }
            return try? JSONDecoder().decode(ParkingReminder.self, from: data)
        }
        set {
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Self.parkingReminderKey)
            } else {
                defaults.removeObject(forKey: Self.parkingReminderKey)
            }
        }
    }
}
