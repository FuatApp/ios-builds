import Foundation

/// Free-Limit (§5.4): 15 EINTRÄGE (nicht Σ count) pro Kalenderjahr.
/// Rückdatierte Einträge zählen gegen ihr eigenes Jahr — einfach + konsistent.
enum FreeLimit {

    /// Maximale kostenlose Einträge pro Kalenderjahr.
    static let maxEntriesPerYear = 15

    /// Ab dieser Anzahl erscheint der dezente Hinweis in der Fang-Liste (§6.2).
    static let hintRange = 12...15

    /// Zählt EINTRÄGE (nicht Fische) im Kalenderjahr `year`.
    static func entriesInYear(catches: [CatchInput], year: Int,
                              calendar: Calendar = .current) -> Int {
        catches.reduce(0) { total, entry in
            calendar.component(.year, from: entry.date) == year ? total + 1 : total
        }
    }

    /// True, wenn ein NEUER Fang mit Fangdatum `date` das Free-Limit reißen würde.
    /// Bearbeiten/Löschen bestehender Fänge ist immer erlaubt (§5.4).
    static func blocksNewEntry(on date: Date, existing: [CatchInput],
                               calendar: Calendar = .current) -> Bool {
        let year = calendar.component(.year, from: date)
        return entriesInYear(catches: existing, year: year, calendar: calendar) >= maxEntriesPerYear
    }
}
