import Foundation

/// Tageswörter aus dem Fenster hinter der gemessenen Kante (SPEC § 6).
public enum BeyondEdge {
    public static let lowFactor = 0.8
    public static let highFactor = 2.5

    public static func window(edge: Int) -> ClosedRange<Int> {
        let low = Int((Double(edge) * lowFactor).rounded(.down))
        let high = max(low, Int((Double(edge) * highFactor).rounded(.up)))
        return low...high
    }

    /// Freigegebene Einträge im Fenster, ohne bekannte Stichwörter und ohne bereits gelernte IDs. Stabil sortiert.
    public static func candidates(_ entries: [GlossEntry], within range: ClosedRange<Int>, skipping ids: Set<String>,
                                  knownHeads: Set<String>) -> [GlossEntry] {
        entries
            .filter { $0.safe && range.contains($0.rank) && !ids.contains($0.id) && !knownHeads.contains($0.headKey) }
            .sorted { ($0.rank, $0.id) < ($1.rank, $1.id) }
    }

    /// Wörter, die wirklich hinter der Kante warten, also ohne den Vorlauf ab 0,8 × Kante (Rechnung der Pro-Seite).
    public static func aheadCount(_ entries: [GlossEntry], edge: Int, skipping ids: Set<String>, knownHeads: Set<String>) -> Int {
        candidates(entries, within: edge...max(edge, window(edge: edge).upperBound), skipping: ids, knownHeads: knownHeads).count
    }

    /// Deterministische Auswahl für einen Kalendertag. Reicht das Fenster nicht, wird es schrittweise geweitet.
    public static func pick(_ entries: [GlossEntry], edge: Int, count: Int, day: Int, salt: UInt64,
                            skipping ids: Set<String>, knownHeads: Set<String>) -> [GlossEntry] {
        guard count > 0 else { return [] }
        var range = window(edge: edge)
        var pool = candidates(entries, within: range, skipping: ids, knownHeads: knownHeads)
        var widenings = 0
        while pool.count < count && widenings < 8 {
            range = Int(Double(range.lowerBound) / 1.25)...Int(Double(range.upperBound) * 1.25)
            pool = candidates(entries, within: range, skipping: ids, knownHeads: knownHeads)
            widenings += 1
        }
        if pool.count < count {
            pool = candidates(entries, within: Int.min...Int.max, skipping: ids, knownHeads: knownHeads)
        }
        var rng = Plumb64(seed: Plumb64.blend(UInt64(bitPattern: Int64(day)), salt))
        return rng.draw(pool, count: count)
    }
}

/// Rechnung für die Pro-Seite: wie lange dauert das Fenster mit 1 bzw. 10 Wörtern am Tag?
public struct PaceSum: Sendable, Equatable {
    public let ahead: Int
    public let daysAtOne: Int
    public let daysAtThree: Int

    public init(ahead: Int) {
        self.ahead = max(0, ahead)
        daysAtOne = self.ahead
        daysAtThree = Int((Double(self.ahead) / 3).rounded(.up))
    }

    /// Gerundet für die Anzeige: ab 1.000 auf Hunderter, sonst auf Zehner.
    public var roundedAhead: Int {
        ahead >= 1000 ? Int((Double(ahead) / 100).rounded()) * 100 : Int((Double(ahead) / 10).rounded()) * 10
    }

    public var yearsAtOne: Double { Double(daysAtOne) / 365.25 }
    public var monthsAtThree: Double { Double(daysAtThree) / 30.44 }
}

/// Kalendertag als fortlaufende Zahl (lokale Zeitzone), damit Tageswort und Wiederholung nicht an Uhrzeiten hängen.
public enum LotDay {
    public static func number(of date: Date, calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let midnight = utc.date(from: parts) ?? date
        return Int((midnight.timeIntervalSince1970 / 86_400).rounded(.down))
    }

    public static func date(of number: Int, calendar: Calendar = .current) -> Date {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let utcMidnight = Date(timeIntervalSince1970: Double(number) * 86_400)
        let parts = utc.dateComponents([.year, .month, .day], from: utcMidnight)
        return calendar.date(from: parts) ?? utcMidnight
    }
}
