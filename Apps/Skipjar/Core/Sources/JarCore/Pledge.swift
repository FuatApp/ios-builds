import Foundation

/// Worauf verzichtet wird.
public enum Vice: String, Codable, CaseIterable, Sendable {
    case sugar
    case alcohol
    case scrolling
    case custom
}

/// Wie ein einzelner Tag ausging.
public enum DayOutcome: String, Codable, Sendable {
    case kept
    case slipped
}

/// Eine Verzichts-Runde mit fester Dauer. Tage werden einzeln eingetragen; bis zu `jokers` Ausrutscher
/// beenden die Runde nicht, erst der nächste gilt als „gebrochen“.
public struct Pledge: Codable, Equatable, Identifiable, Sendable {
    /// Kennung der Runde (gleich bei allen Mitgliedern einer Freunde-Runde), 8 Zeichen Base32.
    public var id: String
    public var vice: Vice
    public var stretch: Stretch
    public var start: DayStamp
    public var length: Int
    /// Eigener Name (Pro, Vice.custom), sonst nil.
    public var label: String?
    /// Tag-Index (0 = Starttag) → Ergebnis.
    public var outcomes: [Int: DayOutcome]
    public var jokers: Int

    public static let standardJokers = 2

    public init(id: String, vice: Vice, stretch: Stretch, start: DayStamp, length: Int, label: String? = nil,
                outcomes: [Int: DayOutcome] = [:], jokers: Int = Pledge.standardJokers) {
        self.id = id
        self.vice = vice
        self.stretch = stretch
        self.start = start
        self.length = max(1, length)
        self.label = label
        self.outcomes = outcomes
        self.jokers = jokers
    }

    public var lastDay: DayStamp { start.adding(days: length - 1) }

    public enum Phase: Equatable, Sendable {
        case upcoming(daysToGo: Int)
        /// `dayNumber` beginnt bei 1.
        case running(dayNumber: Int)
        case finished
    }

    public func phase(on today: DayStamp) -> Phase {
        if today < start { return .upcoming(daysToGo: today.days(until: start)) }
        if today > lastDay { return .finished }
        return .running(dayNumber: start.days(until: today) + 1)
    }

    /// Index eines Kalendertags innerhalb der Runde, nil außerhalb.
    public func index(of day: DayStamp) -> Int? {
        let offset = start.days(until: day)
        return (0..<length).contains(offset) ? offset : nil
    }

    public func outcome(on day: DayStamp) -> DayOutcome? {
        index(of: day).flatMap { outcomes[$0] }
    }

    /// Einen Tag eintragen. Nur Tage der Runde, nicht in der Zukunft.
    @discardableResult
    public mutating func record(_ result: DayOutcome?, on day: DayStamp, today: DayStamp) -> Bool {
        guard day <= today, let slot = index(of: day) else { return false }
        outcomes[slot] = result
        return true
    }

    public var keptDays: Int { outcomes.values.filter { $0 == .kept }.count }
    public var slips: Int { outcomes.values.filter { $0 == .slipped }.count }
    public var jokersLeft: Int { max(0, jokers - slips) }
    /// Mehr Ausrutscher als Joker: in der Freunde-Runde „gebrochen“.
    public var isBroken: Bool { slips > jokers }

    /// Tag (1-basiert), an dem die Runde gebrochen wurde, sonst nil.
    public var brokenOnDay: Int? {
        var count = 0
        for slot in outcomes.keys.sorted() where outcomes[slot] == .slipped {
            count += 1
            if count > jokers { return slot + 1 }
        }
        return nil
    }

    /// Vergangene Tage der Runde ohne Eintrag (ohne heute).
    public func unrecorded(before today: DayStamp) -> [DayStamp] {
        let upper = min(start.days(until: today), length)
        guard upper > 0 else { return [] }
        return (0..<upper).filter { outcomes[$0] == nil }.map { start.adding(days: $0) }
    }

    /// Geschaffte Tage am Stück, rückwärts ab heute (heute zählt nur, wenn schon eingetragen).
    public func currentRun(today: DayStamp) -> Int {
        guard var cursor = index(of: min(today, lastDay)) else { return 0 }
        if outcomes[cursor] == nil { cursor -= 1 }
        var run = 0
        while cursor >= 0, outcomes[cursor] == .kept {
            run += 1
            cursor -= 1
        }
        return run
    }

    /// Füllstand des Glases 0…1.
    public var fill: Double { Double(keptDays) / Double(length) }
}
