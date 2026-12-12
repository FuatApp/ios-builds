import Foundation

/// Ein Testwort der Lotung. `band == nil` heißt: erfundenes Wort (Pseudowort).
public struct SoundingItem: Hashable, Sendable, Codable {
    public let text: String
    public let band: Int?

    public init(text: String, band: Int?) {
        self.text = text
        self.band = band
    }

    public var isPseudo: Bool { band == nil }
}

/// Eine Antwort: „Kenne ich — könnte es erklären“ (true) oder „Kenne ich nicht“ (false).
public struct SoundingAnswer: Hashable, Sendable, Codable {
    public let item: SoundingItem
    public let known: Bool

    public init(item: SoundingItem, known: Bool) {
        self.item = item
        self.known = known
    }
}

/// Itemplan der Lotung (SPEC § 5, Schritte 1–2).
public enum SoundingPlan {
    public static let firstWordsPerBand = 4
    public static let firstPseudo = 12
    public static let secondWords = 30
    public static let secondPseudo = 8
    /// Runde 2 lotet die Bänder Kante−2 … Kante+2.
    public static let reach = 2

    /// Runde 1: je Band 4 Wörter + 12 Pseudowörter, gemischt.
    public static func firstRound(stock: SoundingStock, rng: inout Plumb64) -> [SoundingItem] {
        var real: [SoundingItem] = []
        for (index, band) in stock.bands.enumerated() {
            for word in rng.draw(band.words, count: firstWordsPerBand) {
                real.append(SoundingItem(text: word, band: index))
            }
        }
        let fakes = rng.draw(stock.pseudo, count: firstPseudo).map { SoundingItem(text: $0, band: nil) }
        return weave(real: real, pseudo: fakes, rng: &rng)
    }

    /// Runde 2 (adaptiv): Wörter rund um die grob geschätzte Kante. `precise` = Präzisionslotung (doppelte Länge).
    public static func secondRound(stock: SoundingStock, after answers: [SoundingAnswer], precise: Bool,
                                   rng: inout Plumb64) -> [SoundingItem] {
        guard !stock.bands.isEmpty else { return [] }
        let factor = precise ? 2 : 1
        let used = Set(answers.map(\.item.text))
        let window = edgeWindow(center: roughEdgeBand(stock: stock, answers: answers), bandCount: stock.bands.count)
        let quotas = spread(secondWords * factor, over: window)
        var real: [SoundingItem] = []
        for (band, quota) in quotas {
            let fresh = stock.bands[band].words.filter { !used.contains($0) }
            for word in rng.draw(fresh, count: quota) {
                real.append(SoundingItem(text: word, band: band))
            }
        }
        var unusedFakes = stock.pseudo.filter { !used.contains($0) }
        if unusedFakes.count < secondPseudo * factor { unusedFakes = stock.pseudo }
        let fakes = rng.draw(unusedFakes, count: secondPseudo * factor).map { SoundingItem(text: $0, band: nil) }
        return weave(real: real, pseudo: fakes, rng: &rng)
    }

    /// Band, in dem der korrigierte, geglättete Anteil 0,5 kreuzt.
    public static func roughEdgeBand(stock: SoundingStock, answers: [SoundingAnswer]) -> Int {
        let shares = SoundingScore.profile(answers: answers, bandCount: stock.bands.count).smoothed
        guard let firstBelow = shares.firstIndex(where: { $0 < 0.5 }) else { return max(0, shares.count - 1) }
        guard firstBelow > 0 else { return 0 }
        let above = shares[firstBelow - 1]
        let below = shares[firstBelow]
        return (above - 0.5) < (0.5 - below) ? firstBelow - 1 : firstBelow
    }

    /// Fünf zusammenhängende Bänder um `center`, an den Rändern nach innen verschoben.
    public static func edgeWindow(center: Int, bandCount: Int) -> [Int] {
        guard bandCount > 0 else { return [] }
        let width = min(bandCount, 2 * reach + 1)
        var low = center - reach
        low = max(0, min(low, bandCount - width))
        return Array(low..<(low + width))
    }

    /// Verteilt `total` gleichmäßig; der Rest geht zuerst an die Mitte des Fensters.
    static func spread(_ total: Int, over bands: [Int]) -> [(Int, Int)] {
        guard !bands.isEmpty else { return [] }
        let base = total / bands.count
        var rest = total % bands.count
        let middle = Double(bands.count - 1) / 2
        let byCloseness = bands.indices.sorted { abs(Double($0) - middle) < abs(Double($1) - middle) }
        var quotas = Array(repeating: base, count: bands.count)
        for position in byCloseness where rest > 0 {
            quotas[position] += 1
            rest -= 1
        }
        return zip(bands, quotas).map { ($0, $1) }
    }

    /// Echte Wörter mischen und Pseudowörter in Lücken *hinter* echten Wörtern setzen:
    /// nie als erstes Item, nie zwei Pseudowörter hintereinander.
    static func weave(real: [SoundingItem], pseudo: [SoundingItem], rng: inout Plumb64) -> [SoundingItem] {
        let words = rng.shuffled(real)
        guard !words.isEmpty else { return [] }
        let usable = Array(pseudo.prefix(words.count))
        let gaps = Set(rng.draw(Array(words.indices), count: usable.count))
        var queue = usable[...]
        var woven: [SoundingItem] = []
        woven.reserveCapacity(words.count + usable.count)
        for (index, word) in words.enumerated() {
            woven.append(word)
            if gaps.contains(index), let fake = queue.popFirst() {
                woven.append(fake)
            }
        }
        return woven
    }
}
