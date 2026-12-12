import Foundation

/// Deterministischer Zufall nach dem SplitMix64-Verfahren (Steele, Lea, Flood 2014).
/// Gleicher Startwert → auf jedem Gerät exakt dieselbe Folge (Duell, Tageswort, Bootstrap).
public struct Plumb64: Sendable {
    public private(set) var state: UInt64

    public init(seed: UInt64) {
        state = seed
    }

    public mutating func advance() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }

    /// Gleichverteilte Ganzzahl in 0..<bound ohne Modulo-Schieflage (Verwerfen unterhalb der Schwelle).
    public mutating func below(_ bound: Int) -> Int {
        precondition(bound > 0, "Plumb64.below braucht eine positive Grenze")
        let span = UInt64(bound)
        let floorValue = (0 &- span) % span
        while true {
            let draw = advance()
            if draw >= floorValue { return Int(draw % span) }
        }
    }

    /// Gleichverteilte Kommazahl in [0, 1) mit 53 Bit.
    public mutating func unit() -> Double {
        Double(advance() >> 11) * (1.0 / 9_007_199_254_740_992.0)
    }

    /// Fisher-Yates, von hinten nach vorn.
    public mutating func shuffle<Element>(_ items: inout [Element]) {
        guard items.count > 1 else { return }
        var cursor = items.count - 1
        while cursor > 0 {
            let other = below(cursor + 1)
            if other != cursor { items.swapAt(cursor, other) }
            cursor -= 1
        }
    }

    public mutating func shuffled<Element>(_ items: [Element]) -> [Element] {
        var copy = items
        shuffle(&copy)
        return copy
    }

    /// Höchstens `count` verschiedene Elemente in zufälliger Reihenfolge.
    public mutating func draw<Element>(_ items: [Element], count: Int) -> [Element] {
        Array(shuffled(items).prefix(max(0, count)))
    }

    /// Stabiler 64-Bit-Startwert aus Text (FNV-1a), unabhängig vom Prozess (anders als `Hasher`).
    public static func fingerprint(_ text: String) -> UInt64 {
        var value: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in text.utf8 {
            value ^= UInt64(byte)
            value = value &* 0x0000_0100_0000_01B3
        }
        return value
    }

    /// Zwei Startwerte zu einem verrühren (z. B. Kalendertag + Installations-Salz).
    public static func blend(_ first: UInt64, _ second: UInt64) -> UInt64 {
        var mixer = Plumb64(seed: first ^ (second &* 0xD6E8_FEB8_6659_FD93))
        return mixer.advance()
    }
}
