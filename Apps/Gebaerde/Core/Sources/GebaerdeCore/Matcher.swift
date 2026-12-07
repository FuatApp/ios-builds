import Foundation

/// Ähnlichkeit einer Hand zu einer Vorlage.
/// score = exp(-0,5 · gewichtetes Mittel von z²), z = |Ist − Soll| / Toleranz (gekappt bei 4).
public struct LetterScore: Sendable {
    public let glyph: String
    public let score: Double
    /// z-Wert je bewertetem Merkmal (Merkmale mit Gewicht 0 fehlen).
    public let z: [Feature: Double]

    /// Bestanden: Gesamtwert hoch genug UND kein einzelnes Merkmal grob daneben.
    public var passed: Bool {
        score >= GeometryConstants.passScore && (z.values.max() ?? 0) <= GeometryConstants.passMaxZ
    }
}

public enum Matcher {
    public static func score(_ f: FeatureVector, _ t: LetterTemplate) -> LetterScore {
        var num = 0.0, den = 0.0
        var zs: [Feature: Double] = [:]
        for (feature, target) in t.targets where target.weight > 0 {
            let z = min(abs(f[feature] - target.value) / target.tolerance, GeometryConstants.zCap)
            zs[feature] = z
            num += target.weight * z * z
            den += target.weight
        }
        let s = den > 0 ? exp(-0.5 * num / den) : 0
        return LetterScore(glyph: t.glyph, score: s, z: zs)
    }

    /// Absteigend nach Ähnlichkeit; bei Gleichstand bleibt die Vorlagenreihenfolge (stabil).
    public static func rank(_ f: FeatureVector, among letters: [LetterTemplate]) -> [LetterScore] {
        // Ausdrücklich typisiert: die verkettete Form brauchte 7,8 s Typprüfung (swift-frontend 6.4).
        var scored: [(idx: Int, s: LetterScore)] = []
        scored.reserveCapacity(letters.count)
        for (i, t) in letters.enumerated() {
            scored.append((idx: i, s: score(f, t)))
        }
        scored.sort { (a: (idx: Int, s: LetterScore), b: (idx: Int, s: LetterScore)) -> Bool in
            if a.s.score != b.s.score { return a.s.score > b.s.score }
            return a.idx < b.idx
        }
        return scored.map { $0.s }
    }
}
