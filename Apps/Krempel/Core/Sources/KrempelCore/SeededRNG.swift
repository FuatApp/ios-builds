import Foundation

/// SplitMix64 (RULES.md §1). Ein Lauf hat genau einen Strom; der Zustand ist Teil des Spielstands.
public struct SeededRNG: Codable, Hashable, Sendable {
    public var state: UInt64

    public init(seed: UInt64) {
        state = seed
    }

    public mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// `Int(next() % n)`, n ≥ 1.
    public mutating func below(_ n: Int) -> Int {
        precondition(n >= 1, "below(n) braucht n >= 1")
        return Int(next() % UInt64(n))
    }

    public mutating func d100() -> Int { below(100) }

    /// Gewichtete Wahl über Gewichte in Listenreihenfolge; Gewicht 0 wird nie gewählt.
    public mutating func weightedIndex(_ weights: [Int]) -> Int {
        let total = weights.reduce(0) { $0 + max($1, 0) }
        precondition(total >= 1, "weighted: Summe der Gewichte muss >= 1 sein")
        var r = below(total)
        for (i, w) in weights.enumerated() {
            r -= max(w, 0)
            if r < 0 { return i }
        }
        return weights.count - 1
    }

    public mutating func weighted<K>(_ odds: [Odds<K>]) -> K {
        odds[weightedIndex(odds.map { $0.weight })].key
    }
}
