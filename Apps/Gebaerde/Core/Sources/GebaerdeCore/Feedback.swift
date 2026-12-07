import Foundation

/// Ein konkreter Korrekturhinweis in beiden Sprachen.
public struct Hint: Sendable, Equatable {
    public let feature: Feature?
    public let de: String
    public let en: String
}

public enum FeedbackGenerator {
    static let fingerDE: [Finger: String] = [.index: "Zeigefinger", .middle: "Mittelfinger",
                                             .ring: "Ringfinger", .little: "Kleinen Finger"]
    static let fingerEN: [Finger: String] = [.index: "index finger", .middle: "middle finger",
                                             .ring: "ring finger", .little: "little finger"]

    /// Satz für ein Merkmal; `more` = Sollwert größer als Istwert.
    public static func hint(for feature: Feature, actual: Double, target: Double) -> Hint {
        let more = target > actual
        func h(_ de: String, _ en: String) -> Hint { Hint(feature: feature, de: de, en: en) }
        func pair(_ a: Finger, _ b: Finger) -> Hint {
            let da = fingerDE[a]!.replacingOccurrences(of: "Kleinen", with: "kleinen")
            let db = fingerDE[b]!.replacingOccurrences(of: "Kleinen", with: "kleinen")
            let ea = fingerEN[a]!, eb = fingerEN[b]!
            return more
                ? h("\(da) und \(db) weiter spreizen", "Spread your \(ea) and \(eb) apart")
                : h("\(da) und \(db) aneinanderlegen", "Bring your \(ea) and \(eb) together")
        }
        switch feature {
        case .curlIndex, .curlMiddle, .curlRing, .curlLittle:
            let fin: Finger
            switch feature {
            case .curlIndex: fin = .index
            case .curlMiddle: fin = .middle
            case .curlRing: fin = .ring
            default: fin = .little
            }
            return more
                ? h("\(fingerDE[fin]!) stärker beugen", "Bend your \(fingerEN[fin]!) more")
                : h("\(fingerDE[fin]!) strecken", "Straighten your \(fingerEN[fin]!)")
        case .spreadIM: return pair(.index, .middle)
        case .spreadMR: return pair(.middle, .ring)
        case .spreadRL: return pair(.ring, .little)
        case .crossIM:
            return more
                ? h("Mittelfinger über den Zeigefinger kreuzen", "Cross your middle finger over your index finger")
                : h("Zeige- und Mittelfinger nicht kreuzen", "Uncross your index and middle fingers")
        case .thumbLat:
            return more
                ? h("Daumen weiter Richtung kleinen Finger führen", "Move your thumb toward your little finger")
                : h("Daumen weiter zur Zeigefingerseite führen", "Move your thumb toward your index finger side")
        case .thumbH:
            return more ? h("Daumenspitze höher setzen", "Raise your thumb tip")
                : h("Daumenspitze tiefer setzen", "Lower your thumb tip")
        case .tipTI:
            return more
                ? h("Daumen von der Zeigefingerspitze lösen", "Open the gap between thumb and index fingertip")
                : h("Daumenspitze an die Zeigefingerspitze legen", "Touch your thumb tip to your index fingertip")
        case .tipTM:
            return more
                ? h("Daumen von der Mittelfingerspitze lösen", "Open the gap between thumb and middle fingertip")
                : h("Daumenspitze an die Mittelfingerspitze legen", "Touch your thumb tip to your middle fingertip")
        case .orient:
            return more
                ? h("Hand weiter nach unten bzw. zur Seite kippen", "Tilt your hand further down or sideways")
                : h("Hand weiter aufrichten", "Point your hand more upward")
        case .palmWidth:
            return more
                ? h("Handfläche mehr zur Kamera drehen", "Turn your palm more toward the camera")
                : h("Hand seitlicher zur Kamera drehen", "Turn your hand more sideways to the camera")
        }
    }

    /// Die wichtigsten Korrekturen, sortiert nach gewichteter Abweichung w·z².
    public static func hints(_ f: FeatureVector, for letter: LetterTemplate,
                             maxHints: Int = 2, minZ: Double = 1.0) -> [Hint] {
        let s = Matcher.score(f, letter)
        var items: [(cost: Double, feature: Feature)] = []
        for (feature, z) in s.z where z >= minZ {
            let w = letter.target(feature)?.weight ?? 0
            items.append((w * z * z, feature))
        }
        items.sort { a, b in a.cost != b.cost ? a.cost > b.cost : a.feature.order < b.feature.order }
        return items.prefix(maxHints).map { item in
            hint(for: item.feature, actual: f[item.feature], target: letter.target(item.feature)!.value)
        }
    }
}

/// Ergebnis eines Übungsversuchs für einen Zielbuchstaben.
public struct CoachVerdict: Sendable {
    public enum State: Sendable, Equatable {
        /// Hand nicht vollständig oder nicht sicher erkannt.
        case noReliableHand
        case correct
        case adjust
    }

    public let state: State
    public let score: Double
    public let hints: [Hint]
    /// Ein anderer Buchstabe passt deutlich besser (z. B. "eher N als M").
    public let looksLike: String?
}

/// Bündelt Erkennung, Bewertung und Hinweise für die Übungsansicht.
public struct Coach: Sendable {
    public let library: TemplateLibrary
    public let alphabet: Alphabet
    public var calibration: Calibration?
    /// Abstand, ab dem ein anderer Buchstabe als "sieht eher aus wie" genannt wird.
    public var lookalikeMargin = 0.15

    public init(library: TemplateLibrary, alphabet: Alphabet, calibration: Calibration? = nil) {
        self.library = library
        self.alphabet = alphabet
        self.calibration = calibration
    }

    public func check(_ hand: HandObservation, target glyph: String) -> CoachVerdict {
        guard hand.isReliable(),
              let letter = library.letter(glyph, in: alphabet),
              let f = FeatureExtractor.features(hand, calibration: calibration) else {
            return CoachVerdict(state: .noReliableHand, score: 0, hints: [], looksLike: nil)
        }
        let own = Matcher.score(f, letter)
        let ranking = Matcher.rank(f, among: library.staticLetters(alphabet))
        var looks: String?
        if let best = ranking.first, best.glyph != glyph, best.score > own.score + lookalikeMargin {
            looks = best.glyph
        }
        if own.passed {
            return CoachVerdict(state: .correct, score: own.score, hints: [], looksLike: nil)
        }
        return CoachVerdict(state: .adjust, score: own.score,
                            hints: FeedbackGenerator.hints(f, for: letter), looksLike: looks)
    }

    /// Bewegte Buchstaben: Aufnahme als Bildfolge.
    public func check(_ frames: [HandObservation], target glyph: String) -> CoachVerdict {
        let usable = frames.filter { $0.isReliable() }
        guard let letter = library.letter(glyph, in: alphabet), let m = letter.motion,
              usable.count >= 8,
              let r = MotionMatcher.evaluate(usable, letter: letter, calibration: calibration),
              let start = MotionMatcher.startShape(usable, calibration: calibration) else {
            return CoachVerdict(state: .noReliableHand, score: 0, hints: [], looksLike: nil)
        }
        if r.passed {
            return CoachVerdict(state: .correct, score: r.total, hints: [], looksLike: nil)
        }
        var hints = r.shape.passed ? [] : FeedbackGenerator.hints(start, for: letter, maxHints: 1)
        if r.pathScore < GeometryConstants.passScore {
            hints.append(Hint(feature: nil, de: m.hintDE, en: m.hintEN))
        }
        return CoachVerdict(state: .adjust, score: r.total, hints: hints, looksLike: nil)
    }
}
