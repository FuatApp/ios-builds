import Foundation

/// Takt des Clips „So entstand es“: Wo viel Licht dazukommt, läuft der Clip in Ruhe; Pausen, in denen
/// sich das Bild nicht ändert, werden gerafft. Reine Rechnung, ohne Bilder prüfbar.
public struct StoryTempo: Equatable, Sendable {
    /// Anteil der Laufzeit (0 … 1), bei dem jeder Zwischenstand erreicht ist. Erster 0, letzter 1.
    public let marks: [Double]

    /// Dieser Teil der Laufzeit wird gleichmäßig verteilt, der Rest nach Lichtzuwachs.
    public static let evenPart = 0.35
    /// Kein Schritt dauert länger als das So-vielfache des Durchschnitts (Blitz am Ende).
    public static let ceiling = 4.0

    /// `growth[i]` = wie stark sich Zwischenstand i + 1 von i unterscheidet (beliebige Einheit, ≥ 0).
    public init(growth: [Double]) {
        guard !growth.isEmpty else { marks = [0]; return }
        let even = 1 / Double(growth.count)
        let safe = growth.map { $0.isFinite ? max($0, 0) : 0 }
        let total = safe.reduce(0, +)
        let wanted = safe.map { gain -> Double in
            guard total > 0 else { return even }
            return min(Self.evenPart * even + (1 - Self.evenPart) * gain / total, Self.ceiling * even)
        }
        let sum = wanted.reduce(0, +)
        var reached = 0.0
        var line = [0.0]
        for weight in wanted {
            reached += weight / sum
            line.append(min(reached, 1))
        }
        line[line.count - 1] = 1
        marks = line
    }

    /// Welche zwei Zwischenstände bei `share` (0 … 1) überblendet werden, und wie weit.
    public func spot(at share: Double) -> (lower: Int, blend: Double) {
        guard marks.count > 1 else { return (0, 0) }
        let place = min(max(share, 0), 1)
        var low = 0
        var high = marks.count - 1
        while high - low > 1 {
            let middle = (low + high) / 2
            if marks[middle] <= place { low = middle } else { high = middle }
        }
        let width = marks[high] - marks[low]
        return (low, width > 0 ? min(max((place - marks[low]) / width, 0), 1) : 1)
    }
}
