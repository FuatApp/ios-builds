import Foundation

/// Ein Freund in der Runde, so wie sein letzter geteilter Stand ihn zeigt.
public struct Mate: Codable, Equatable, Identifiable, Sendable {
    public var nickname: String
    public var dayNumber: Int
    public var kept: Int
    public var slips: Int
    public var isSelf: Bool

    public var id: String { (isSelf ? "self:" : "mate:") + nickname.lowercased() }
    public var isBroken: Bool { slips > Pledge.standardJokers }

    public init(nickname: String, dayNumber: Int, kept: Int, slips: Int, isSelf: Bool = false) {
        self.nickname = nickname
        self.dayNumber = dayNumber
        self.kept = kept
        self.slips = slips
        self.isSelf = isSelf
    }
}

/// Die Freunde einer Runde (ohne einen selbst; man selbst kommt aus der eigenen Runde dazu).
public struct Huddle: Codable, Equatable, Sendable {
    public var roundID: String
    public var mates: [Mate]

    public init(roundID: String, mates: [Mate] = []) {
        self.roundID = roundID
        self.mates = mates
    }

    public enum Verdict: Equatable, Sendable {
        case joined(String)
        case refreshed(String)
        /// Der eingefügte Stand ist älter als der bekannte.
        case outdated(String)
        case otherRound
        case mine
    }

    /// Nimmt einen geteilten Stand auf. Der eigene Name wird nicht als Freund geführt.
    public mutating func absorb(_ standing: Standing, myName: String) -> Verdict {
        guard standing.roundID == roundID else { return .otherRound }
        let key = standing.nickname.lowercased()
        if key == myName.lowercased() { return .mine }
        let fresh = Mate(nickname: standing.nickname, dayNumber: standing.dayNumber, kept: standing.kept, slips: standing.slips)
        if let slot = mates.firstIndex(where: { $0.nickname.lowercased() == key }) {
            if mates[slot].dayNumber > standing.dayNumber { return .outdated(standing.nickname) }
            mates[slot] = fresh
            return .refreshed(standing.nickname)
        }
        mates.append(fresh)
        return .joined(standing.nickname)
    }

    public mutating func remove(_ nickname: String) {
        mates.removeAll { $0.nickname.lowercased() == nickname.lowercased() }
    }

    /// Rangliste „wer bricht zuerst“: Ungebrochene vorn, dann mehr geschaffte Tage, dann weniger Ausrutscher.
    public static func ranking(_ people: [Mate]) -> [Mate] {
        people.sorted { lhs, rhs in
            if lhs.isBroken != rhs.isBroken { return !lhs.isBroken }
            if lhs.kept != rhs.kept { return lhs.kept > rhs.kept }
            if lhs.slips != rhs.slips { return lhs.slips < rhs.slips }
            return lhs.nickname.localizedCaseInsensitiveCompare(rhs.nickname) == .orderedAscending
        }
    }
}
