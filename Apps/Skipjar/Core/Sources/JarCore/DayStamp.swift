import Foundation

/// Ein Kalendertag ohne Uhrzeit und Zeitzone. `serial` zählt die Tage seit dem 01.01.1970 (proleptisch
/// gregorianisch), damit Abstände reine Ganzzahl-Rechnung bleiben.
public struct DayStamp: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    public let serial: Int

    public init(serial: Int) { self.serial = serial }

    /// Tage seit 1970 nach dem Verfahren „days from civil“ (H. Hinnant), ohne Foundation-Kalender.
    public init(year: Int, month: Int, day: Int) {
        let shifted = month <= 2 ? year - 1 : year
        let era = (shifted >= 0 ? shifted : shifted - 399) / 400
        let yoe = shifted - era * 400
        let mp = (month + 9) % 12
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        serial = era * 146_097 + doe - 719_468
    }

    public var year: Int { civil.0 }
    public var month: Int { civil.1 }
    public var day: Int { civil.2 }

    /// Rückrechnung „civil from days“.
    private var civil: (Int, Int, Int) {
        let z = serial + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, d)
    }

    public func adding(days count: Int) -> DayStamp { DayStamp(serial: serial + count) }

    public func days(until later: DayStamp) -> Int { later.serial - serial }

    /// Wochentag 1 = Montag … 7 = Sonntag (01.01.1970 war ein Donnerstag).
    public var isoWeekday: Int { ((serial % 7) + 7 + 3) % 7 + 1 }

    public static func < (lhs: DayStamp, rhs: DayStamp) -> Bool { lhs.serial < rhs.serial }

    /// Tag eines Zeitpunkts im angegebenen Kalender (Zeitzone des Geräts).
    public static func of(_ moment: Date, calendar: Calendar = .current) -> DayStamp {
        let parts = calendar.dateComponents([.year, .month, .day], from: moment)
        return DayStamp(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// Mittag dieses Tages im angegebenen Kalender (für Datumsanzeigen).
    public func noon(calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date(timeIntervalSince1970: 0)
    }

    /// „2027-01-17“
    public var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    /// Liest „2027-01-17“.
    public init?(iso text: String) {
        let bits = text.split(separator: "-").compactMap { Int($0) }
        guard bits.count == 3, (1...12).contains(bits[1]), (1...31).contains(bits[2]) else { return nil }
        self.init(year: bits[0], month: bits[1], day: bits[2])
    }
}
