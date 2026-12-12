import Foundation

/// Welche Art von Zeitraum eine Runde hat.
public enum Stretch: String, Codable, CaseIterable, Sendable {
    /// 01.–31. Januar
    case january
    /// Aschermittwoch bis Karsamstag (Fastenzeit bis Ostern)
    case lent
    /// 30 Tage ab Starttag
    case thirty
    /// frei gewählte Länge (Pro)
    case open
}

/// Kalender-Rechnungen für die Zeiträume.
public enum Season {
    /// Ostersonntag nach dem anonymen gregorianischen Verfahren (Meeus/Jones/Butcher).
    public static func easterSunday(_ year: Int) -> DayStamp {
        let a = year % 19
        let b = year / 100
        let c = year % 100
        let d = b / 4
        let e = b % 4
        let f = (b + 8) / 25
        let g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4
        let k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31
        let day = ((h + l - 7 * m + 114) % 31) + 1
        return DayStamp(year: year, month: month, day: day)
    }

    /// Aschermittwoch = 46 Tage vor Ostersonntag.
    public static func ashWednesday(_ year: Int) -> DayStamp { easterSunday(year).adding(days: -46) }

    /// Beginn und Länge des nächsten passenden Zeitraums, aus Sicht von `today`.
    /// Läuft der Zeitraum gerade, zählt der laufende; ist er vorbei, der des nächsten Jahres.
    public static func window(_ stretch: Stretch, from today: DayStamp, openLength: Int = 21) -> (start: DayStamp, length: Int) {
        switch stretch {
        case .january:
            var year = today.year
            if today > DayStamp(year: year, month: 1, day: 31) { year += 1 }
            return (DayStamp(year: year, month: 1, day: 1), 31)
        case .lent:
            var year = today.year
            if today >= easterSunday(year) { year += 1 }
            let start = ashWednesday(year)
            return (start, start.days(until: easterSunday(year)))
        case .thirty:
            return (today, 30)
        case .open:
            return (today, max(3, min(openLength, 120)))
        }
    }
}
