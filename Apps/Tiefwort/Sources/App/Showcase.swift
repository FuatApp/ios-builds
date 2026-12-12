import Foundation
import LotCore

/// Vorführzustand für Store-Bilder und UI-Tests: zwei Lotungen, Tageswörter, fällige Wiederholungen.
/// Alles aus den echten Wortdaten und deterministisch (fester Tag, festes Salz, fester Proband).
enum Showcase {
    @MainActor
    static func prepare(_ logbook: Logbook) {
        let preferred = LotSwitches.showcaseWorld
            ?? ((Locale.preferredLanguages.first ?? "en").hasPrefix("de") ? "de" : "en")
        let world = WordWorld(rawValue: preferred) ?? .en
        let day = LotSwitches.showcaseDay
        var prepared = LogbookState(salt: 0x4C4F_5455_4E47_2027)
        prepared.world = world
        prepared.installDay = day - 70
        guard let stock = logbook.shelf.stock(world) else {
            logbook.replaceForShowcase(prepared)
            return
        }
        let earlier = simulate(stock: stock, edge: 17_500, seed: 11)
        let latest = simulate(stock: stock, edge: 23_000, seed: 29)
        prepared.soundings = [
            SoundingRecord(id: UUID(), day: day - 63, world: world, precise: false, reading: earlier.reading,
                           knownHeads: earlier.known),
            SoundingRecord(id: UUID(), day: day, world: world, precise: false, reading: latest.reading,
                           knownHeads: latest.known)
        ]
        // Wiederholungen: einige fällig, einige sitzen schon.
        var deck = RecallBoxes()
        let entries = logbook.shelf.gloss(world)
        // Tageswort auf den Store-Bildern: ein Eintrag mit Beispielsatz und Herkunft.
        let star = entries.filter { $0.w == (world == .de ? "vermaledeit" : "jocular") }.prefix(1)
        if let star = star.first {
            prepared.schedule[world.rawValue] = [SlipDay(day: day, ids: [star.id])]
            prepared.scheduleEdge[world.rawValue] = latest.reading.edgeRank
        }
        let older = BeyondEdge.pick(entries, edge: latest.reading.edgeRank, count: 9, day: day - 20, salt: prepared.salt,
                                    skipping: Set(star.map(\.id)), knownHeads: Set(latest.known))
        for (index, entry) in older.enumerated() {
            if index < 5 {
                deck.shelveAsKnown(entry.id, day: day - 2)
            } else {
                deck.enroll(entry.id, day: day - 3)
            }
        }
        prepared.recall[world.rawValue] = deck
        prepared.duels = [DuelRecord(id: UUID(), day: day - 1, world: world, seed: 0x2A17_0B5E, startedByMe: true,
                                     myScore: 8, mySeconds: 64, theirScore: 6, theirSeconds: 88)]
        logbook.replaceForShowcase(prepared)
        logbook.refreshPlan(pro: LotSwitches.forcePro)
    }

    /// Simulierter Proband mit scharfer Kante bei `edge`, kaum Raten.
    static func simulate(stock: SoundingStock, edge: Int, seed: UInt64) -> (reading: SoundingReading, known: [String]) {
        var rng = Plumb64(seed: seed)
        var pilot = SoundingPilot(stock: stock, precise: false, rng: &rng)
        while let item = pilot.current {
            pilot.answer(knows(item, stock: stock, edge: edge, rng: &rng))
        }
        let answers = pilot.answers
        let reading = SoundingScore.read(answers: answers, stock: stock)
        let known = answers.filter { !$0.item.isPseudo && $0.known }.map { GlossEntry.headKey($0.item.text) }
        return (reading, known)
    }

    /// Store-Bild 1: An dieser Stelle der Vorführ-Lotung steht ein reizvolles Wort, das wirklich im Testbestand ist.
    static let starPosition = 23
    static let starWords: [WordWorld: [String]] = [.de: ["pittoresk", "Luftschloss"], .en: ["alacrity", "aphorism"]]

    static func starItem(_ world: WordWorld, stock: SoundingStock) -> SoundingItem? {
        for word in starWords[world] ?? [] {
            if let band = stock.bands.firstIndex(where: { $0.words.contains(word) }) { return SoundingItem(text: word, band: band) }
        }
        return nil
    }

    /// Antwort eines Probanden, der Wörter bis etwa `edge` kennt. Auch für den Schnelldurchlauf im UI-Test.
    static func knows(_ item: SoundingItem, stock: SoundingStock, edge: Int, rng: inout Plumb64) -> Bool {
        guard let band = item.band, band < stock.bands.count else { return rng.unit() < 0.03 }
        let distance = stock.bands[band].logMiddle - log(Double(max(1, edge)))
        let chance = 1 / (1 + exp(4 * distance))
        return rng.unit() < chance
    }
}
