import Foundation

/// Ergebnis einer Lotung (SPEC § 5, Schritte 3–9).
public struct SoundingReading: Codable, Sendable, Equatable {
    public enum Trust: String, Codable, Sendable {
        /// Rateneigung ≤ 0,25.
        case solid
        /// 0,25 < Rateneigung ≤ 0,40: Ergebnis mit Hinweis „unsicher“.
        case shaky
        /// Rateneigung > 0,40: kein Ergebnis, Bitte um neue Lotung.
        case void
    }

    public let trust: Trust
    public let guessRate: Double
    public let shares: [Double]
    public let estimate: Int
    public let low: Int
    public let high: Int
    public let edgeRank: Int
    public let universe: Int
    public let itemCount: Int

    /// Grobe Rundung für die Anzeige: unter 10.000 auf 500, darüber auf 1.000. Mehr gibt die Messung nicht her.
    static func coarse(_ value: Int) -> Int {
        let step = value < 10_000 ? 500 : 1_000
        return Int((Double(value) / Double(step)).rounded()) * step
    }

    public var edgeShown: Int { max(100, SoundingReading.coarse(edgeRank)) }
    public var shownMiddle: Int { min(shownHigh, max(shownLow, SoundingReading.coarse(estimate))) }

    /// Bereich für die Anzeige, nach außen gerundet (unter 10.000 auf 500, darüber auf 1.000).
    public var shownLow: Int {
        let step = low < 10_000 ? 500 : 1_000
        return low / step * step
    }

    public var shownHigh: Int {
        let step = high < 10_000 ? 500 : 1_000
        return min(universe, (high + step - 1) / step * step)
    }

    public var depthStage: Int { DepthScale.stage(estimate: estimate, universe: universe) }
}

/// Tiefenstufen nach Anteil am Universum. Bewusst keine Vergleiche mit anderen Testern.
public enum DepthScale {
    /// Obergrenzen der Stufen 0…5 als Anteil; Stufe 6 = darüber.
    public static let bounds: [Double] = [0.08, 0.16, 0.26, 0.38, 0.52, 0.68]
    public static let stageCount = 7

    public static func stage(estimate: Int, universe: Int) -> Int {
        guard universe > 0 else { return 0 }
        let share = Double(estimate) / Double(universe)
        return bounds.firstIndex(where: { share < $0 }) ?? bounds.count
    }
}

public enum SoundingScore {
    public static let shakyAbove = 0.25
    public static let voidAbove = 0.40

    /// Rateneigung f = (Ja bei Pseudowörtern + 0,5) / (Anzahl Pseudowörter + 1). Nur für die Ampel „unsicher/ungültig“.
    public static func guessRate(yes: Int, of total: Int) -> Double {
        (Double(yes) + 0.5) / (Double(total) + 1)
    }

    /// Antworten je Band + Pseudowörter, als Zähler.
    public struct AnswerSheet: Sendable, Equatable {
        public var bandYes: [Int]
        public var bandTotal: [Int]
        public var fakeYes: Int
        public var fakeTotal: Int
    }

    public static func tally(_ answers: [SoundingAnswer], bandCount: Int) -> AnswerSheet {
        var tally = AnswerSheet(bandYes: Array(repeating: 0, count: bandCount), bandTotal: Array(repeating: 0, count: bandCount),
                          fakeYes: 0, fakeTotal: 0)
        for answer in answers {
            if let band = answer.item.band {
                guard band >= 0 && band < bandCount else { continue }
                tally.bandTotal[band] += 1
                if answer.known { tally.bandYes[band] += 1 }
            } else {
                tally.fakeTotal += 1
                if answer.known { tally.fakeYes += 1 }
            }
        }
        return tally
    }

    public static func hundreds(_ value: Double) -> Int {
        Int((value / 100).rounded()) * 100
    }

    /// Vollständige Auswertung. Ohne Zufall: gleiche Antworten → gleiches Ergebnis.
    public static func read(answers: [SoundingAnswer], stock: SoundingStock) -> SoundingReading {
        let sheet = tally(answers, bandCount: stock.bands.count)
        var odds = DepthOdds(stock: stock)
        for band in stock.bands.indices {
            odds.take(band: band, known: true, times: sheet.bandYes[band])
            odds.take(band: band, known: false, times: sheet.bandTotal[band] - sheet.bandYes[band])
        }
        odds.take(band: nil, known: true, times: sheet.fakeYes)
        odds.take(band: nil, known: false, times: sheet.fakeTotal - sheet.fakeYes)
        let found = odds.finding()
        // Kein einziges Wort gekannt: 0, nicht der kleinste Gitterwert.
        let nothing = odds.yesCount == 0
        let point = nothing ? 0 : min(stock.universe, hundreds(found.words))
        let guess = guessRate(yes: sheet.fakeYes, of: sheet.fakeTotal)
        let trust: SoundingReading.Trust = guess > voidAbove ? .void : guess > shakyAbove ? .shaky : .solid
        return SoundingReading(trust: trust, guessRate: guess, shares: nothing ? stock.bands.map { _ in 0 } : found.shares,
                               estimate: point, low: nothing ? 0 : min(point, hundreds(found.low)),
                               high: max(point, min(stock.universe, hundreds(found.high))),
                               edgeRank: max(1, Int(found.edge.rounded())), universe: stock.universe, itemCount: answers.count)
    }
}
