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

/// Umfang der Lotung (SPEC § 5). Normal 106 Wörter (≈ 3 min), Präzisionslotung 144.
public enum SoundingPlan {
    /// Auftakt: so viele Wörter aus jedem Band, gemischt; danach wählt die Rechnung das Band.
    public static let openingPerBand = 2

    public static func realCount(precise: Bool) -> Int { precise ? 116 : 86 }
    public static func fakeCount(precise: Bool) -> Int { precise ? 28 : 20 }
    public static func total(precise: Bool) -> Int { realCount(precise: precise) + fakeCount(precise: precise) }

    /// Reihenfolge echt/erfunden (true = erfunden): nie als Erstes, nie zwei erfundene hintereinander.
    static func rhythm(real: Int, fakes: Int, rng: inout Plumb64) -> [Bool] {
        guard real > 0 else { return [] }
        let gaps = Set(rng.draw(Array(0..<real), count: min(fakes, real)))
        var beats: [Bool] = []
        beats.reserveCapacity(real + gaps.count)
        for index in 0..<real {
            beats.append(false)
            if gaps.contains(index) { beats.append(true) }
        }
        return beats
    }
}

/// Führt durch eine Lotung: gibt Wort für Wort heraus und wählt nach jeder Antwort das Band, das am meisten klärt.
/// Gleicher Startwert und gleiche Antworten → gleiche Wörter.
public struct SoundingPilot: Sendable {
    public private(set) var answers: [SoundingAnswer] = []
    public private(set) var current: SoundingItem?
    public var total: Int { beats.count }

    private let stock: SoundingStock
    private var odds: DepthOdds
    private let beats: [Bool]
    private var opening: [Int]
    private var fakes: [String]
    /// Je Band die noch nicht gezeigten Wörter in gemischter Reihenfolge.
    private var decks: [[String]]

    public init(stock: SoundingStock, precise: Bool, rng: inout Plumb64) {
        self.stock = stock
        odds = DepthOdds(stock: stock)
        let available = stock.bands.reduce(0) { $0 + $1.words.count }
        beats = SoundingPlan.rhythm(real: min(available, SoundingPlan.realCount(precise: precise)),
                                    fakes: min(stock.pseudo.count, SoundingPlan.fakeCount(precise: precise)), rng: &rng)
        opening = rng.shuffled(Array(repeating: Array(stock.bands.indices), count: SoundingPlan.openingPerBand).flatMap { $0 })
        fakes = rng.draw(stock.pseudo, count: beats.filter { $0 }.count)
        decks = []
        for band in stock.bands { decks.append(rng.shuffled(band.words)) }
        current = nextItem()
    }

    public mutating func answer(_ known: Bool) {
        guard let item = current else { return }
        answers.append(SoundingAnswer(item: item, known: known))
        odds.take(band: item.band, known: known)
        current = nextItem()
    }

    private mutating func nextItem() -> SoundingItem? {
        guard answers.count < beats.count else { return nil }
        if beats[answers.count], let fake = fakes.popLast() { return SoundingItem(text: fake, band: nil) }
        while let band = opening.popLast() {
            if let word = decks[band].popLast() { return SoundingItem(text: word, band: band) }
        }
        guard let band = odds.sharpestBand(among: decks.indices.filter { !decks[$0].isEmpty }),
              let word = decks[band].popLast() else { return nil }
        return SoundingItem(text: word, band: band)
    }
}
