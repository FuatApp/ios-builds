import XCTest
import LotCore

/// Kleine, künstliche Wortdaten für die Regeln (die echten Dateien prüft LexiconFileTests).
enum LotFixture {
    /// 14 logarithmische Bänder über die Ränge 1…100.000, je 150 Wörter „b<Band>r<Rang>“, 420 Pseudowörter.
    static func stock(bandCount: Int = 14, universe: Int = 100_000) -> SoundingStock {
        var bands: [SoundingBand] = []
        var from = 1
        for index in 0..<bandCount {
            let to = index == bandCount - 1 ? universe
                : max(from, Int(exp(Double(index + 1) * log(Double(universe)) / Double(bandCount)).rounded()))
            var words: [String] = []
            for step in 0..<150 {
                let rank = from + (to - from) * step / 150
                words.append("b\(index)r\(rank)i\(step)")
            }
            bands.append(SoundingBand(id: "\(index)", rankFrom: from, rankTo: to, words: words))
            from = to + 1
        }
        let fakes = (0..<420).map { "zq\($0)x" }
        return SoundingStock(lang: "xx", version: "test", universe: universe, bands: bands, pseudo: fakes)
    }

    static func rank(of word: String) -> Int {
        guard let r = word.range(of: "r"), let i = word.range(of: "i", range: r.upperBound..<word.endIndex) else { return 1 }
        return Int(word[r.upperBound..<i.lowerBound]) ?? 1
    }

    /// Lerneinträge mit Rängen 3.000…60.000, abwechselnd Nomen/Verb/Adjektiv.
    static func gloss(count: Int = 400) -> [GlossEntry] {
        let kinds = ["noun", "verb", "adj"]
        return (0..<count).map { index in
            let rank = 3_000 + index * 57_000 / max(1, count - 1)
            return GlossEntry(id: "g\(index)", w: "wort\(index)", rank: rank, pos: kinds[index % 3],
                              g: index % 3 == 0 ? "f" : nil, def: "Bedeutung \(index)", ex: "Beispiel \(index)",
                              ety: nil, safe: index % 50 != 7, src: "test")
        }
    }

    /// Lotung eines Probanden (Runde 1 + 2) mit `answer` je Item.
    static func sound(_ stock: SoundingStock, seed: UInt64, precise: Bool = false,
                      answer: (SoundingItem, inout Plumb64) -> Bool) -> [SoundingAnswer] {
        var rng = Plumb64(seed: seed)
        var answers: [SoundingAnswer] = []
        for item in SoundingPlan.firstRound(stock: stock, rng: &rng) {
            answers.append(SoundingAnswer(item: item, known: answer(item, &rng)))
        }
        for item in SoundingPlan.secondRound(stock: stock, after: answers, precise: precise, rng: &rng) {
            answers.append(SoundingAnswer(item: item, known: answer(item, &rng)))
        }
        return answers
    }
}

final class LotCoreRuleTests: XCTestCase {
    // MARK: Zufall

    func testPlumbMatchesSplitMixReference() {
        var zero = Plumb64(seed: 0)
        XCTAssertEqual(zero.advance(), 16_294_208_416_658_607_535)
        XCTAssertEqual(zero.advance(), 7_960_286_522_194_355_700)
        XCTAssertEqual(zero.advance(), 487_617_019_471_545_679)
        var other = Plumb64(seed: 1_234_567)
        XCTAssertEqual(other.advance(), 6_457_827_717_110_365_317)
        XCTAssertEqual(other.advance(), 3_203_168_211_198_807_973)
        XCTAssertEqual(other.advance(), 9_817_491_932_198_370_423)
    }

    func testPlumbBelowStaysInRangeAndShuffleKeepsElements() {
        var rng = Plumb64(seed: 99)
        for bound in [1, 2, 3, 7, 100, 1_000_003] {
            for _ in 0..<200 { XCTAssertTrue((0..<bound).contains(rng.below(bound))) }
        }
        let shuffled = rng.shuffled(Array(0..<50))
        XCTAssertEqual(shuffled.sorted(), Array(0..<50))
        XCTAssertNotEqual(shuffled, Array(0..<50))
    }

    // MARK: Korrektur, Rateneigung, Glättung

    func testGuessRateAndCorrection() {
        XCTAssertEqual(SoundingScore.guessRate(yes: 0, of: 12), 0.5 / 13, accuracy: 1e-12)
        XCTAssertEqual(SoundingScore.guessRate(yes: 3, of: 20), 3.5 / 21, accuracy: 1e-12)
        XCTAssertEqual(SoundingScore.corrected(hit: 0.6, guess: 0.2), 0.5, accuracy: 1e-12)
        XCTAssertEqual(SoundingScore.corrected(hit: 0.1, guess: 0.3), 0)
        XCTAssertEqual(SoundingScore.corrected(hit: 1, guess: 0.3), 1, accuracy: 1e-12)
    }

    func testPoolAdjacentViolatorsIsMonotoneAndKeepsWeightedMean() {
        let values = [0.9, 0.95, 0.5, 0.6, 0.62, 0.1, 0.3]
        let weights = [4.0, 4, 6, 6, 2, 4, 1]
        let flat = SoundingScore.monotoneFalling(values, weights: weights)
        XCTAssertEqual(flat.count, values.count)
        for index in 1..<flat.count { XCTAssertLessThanOrEqual(flat[index], flat[index - 1] + 1e-12) }
        let before = zip(values, weights).map(*).reduce(0, +)
        let after = zip(flat, weights).map(*).reduce(0, +)
        XCTAssertEqual(before, after, accuracy: 1e-9)
        XCTAssertEqual(SoundingScore.monotoneFalling([1, 0.8, 0.2], weights: [1, 1, 1]), [1, 0.8, 0.2])
    }

    func testAllYesGivesUniverseAndAllNoGivesZero() {
        let stock = LotFixture.stock()
        let yes = LotFixture.sound(stock, seed: 1) { item, _ in !item.isPseudo }
        let reading = SoundingScore.read(answers: yes, stock: stock)
        XCTAssertEqual(reading.estimate, stock.universe)
        XCTAssertEqual(reading.trust, .solid)

        let everything = LotFixture.sound(stock, seed: 2) { _, _ in true }
        XCTAssertEqual(SoundingScore.read(answers: everything, stock: stock).estimate, stock.universe)

        let none = LotFixture.sound(stock, seed: 3) { _, _ in false }
        let empty = SoundingScore.read(answers: none, stock: stock)
        XCTAssertEqual(empty.estimate, 0)
        XCTAssertEqual(empty.low, 0)
    }

    func testPseudoWordThresholds() {
        let stock = LotFixture.stock()
        func reading(fakeYes: Int) -> SoundingReading {
            var answers: [SoundingAnswer] = []
            for (index, band) in stock.bands.enumerated() {
                for word in band.words.prefix(4) { answers.append(SoundingAnswer(item: SoundingItem(text: word, band: index), known: index < 9)) }
            }
            for (index, fake) in stock.pseudo.prefix(12).enumerated() {
                answers.append(SoundingAnswer(item: SoundingItem(text: fake, band: nil), known: index < fakeYes))
            }
            return SoundingScore.read(answers: answers, stock: stock)
        }
        XCTAssertEqual(reading(fakeYes: 2).trust, .solid)   // f = 2,5/13 ≈ 0,19
        XCTAssertEqual(reading(fakeYes: 3).trust, .shaky)   // f = 3,5/13 ≈ 0,27
        XCTAssertEqual(reading(fakeYes: 5).trust, .void)    // f = 5,5/13 ≈ 0,42
        XCTAssertEqual(reading(fakeYes: 5).guessRate, 5.5 / 13, accuracy: 1e-12)
    }

    func testBootstrapIsDeterministicAndContainsEstimate() {
        let stock = LotFixture.stock()
        let answers = LotFixture.sound(stock, seed: 7) { item, rng in
            item.isPseudo ? rng.unit() < 0.05 : LotFixture.rank(of: item.text) < 15_000 || rng.unit() < 0.1
        }
        let first = SoundingScore.read(answers: answers, stock: stock)
        let second = SoundingScore.read(answers: answers, stock: stock)
        XCTAssertEqual(first, second)
        XCTAssertLessThanOrEqual(first.low, first.estimate)
        XCTAssertGreaterThanOrEqual(first.high, first.estimate)
        XCTAssertLessThan(first.low, first.high)
        XCTAssertEqual(first.estimate % 100, 0)
        XCTAssertLessThanOrEqual(first.high, stock.universe)
    }

    /// Simulierter Proband mit wahrer Kante 20.000 (scharfe logistische Kurve, 5 % Raten bei Pseudowörtern):
    /// Median aus sieben Lotungen liegt innerhalb ±20 % der wahren Wortzahl und der Kante.
    func testSimulatedRespondentWithEdgeTwentyThousand() {
        let stock = LotFixture.stock()
        let edge = 20_000.0
        func knows(_ rank: Int) -> Double { 1 / (1 + exp(12 * (log(Double(rank)) - log(edge)))) }
        var truth = 0.0
        for rank in 1...stock.universe { truth += knows(rank) }
        var estimates: [Int] = []
        var edges: [Int] = []
        for seed in 0..<7 {
            let answers = LotFixture.sound(stock, seed: UInt64(1_000 + seed)) { item, rng in
                item.isPseudo ? rng.unit() < 0.05 : rng.unit() < knows(LotFixture.rank(of: item.text))
            }
            let reading = SoundingScore.read(answers: answers, stock: stock)
            estimates.append(reading.estimate)
            edges.append(reading.edgeRank)
        }
        let medianEstimate = Double(estimates.sorted()[3])
        let medianEdge = Double(edges.sorted()[3])
        XCTAssertEqual(medianEstimate, truth, accuracy: truth * 0.2, "Schätzungen \(estimates), wahr \(Int(truth))")
        XCTAssertEqual(medianEstimate, edge, accuracy: edge * 0.2)
        XCTAssertEqual(medianEdge, edge, accuracy: edge * 0.35, "Kanten \(edges)")
    }

    func testEdgeRankInterpolatesBetweenBandMiddles() {
        let stock = LotFixture.stock(bandCount: 4, universe: 10_000)
        let shares = [1.0, 0.8, 0.2, 0.0]
        let rank = SoundingScore.edgeRank(shares: shares, stock: stock)
        let lower = exp(stock.bands[1].logMiddle)
        let upper = exp(stock.bands[2].logMiddle)
        XCTAssertGreaterThan(Double(rank), lower)
        XCTAssertLessThan(Double(rank), upper)
        XCTAssertEqual(Double(rank), exp((stock.bands[1].logMiddle + stock.bands[2].logMiddle) / 2), accuracy: 2)
        // Alles bekannt: Kante liegt hinter der Mitte des letzten Bandes.
        XCTAssertGreaterThan(Double(SoundingScore.edgeRank(shares: [1, 1, 1, 1], stock: stock)), exp(stock.bands[3].logMiddle))
    }

    func testDepthStagesFollowShareOfUniverse() {
        XCTAssertEqual(DepthScale.stage(estimate: 0, universe: 100_000), 0)
        XCTAssertEqual(DepthScale.stage(estimate: 20_000, universe: 100_000), 2)
        XCTAssertEqual(DepthScale.stage(estimate: 100_000, universe: 100_000), 6)
        XCTAssertEqual(DepthScale.stageCount, 7)
    }

    // MARK: Itemplan

    func testFirstRoundCountsAndPseudoRules() {
        let stock = LotFixture.stock()
        var rng = Plumb64(seed: 5)
        let items = SoundingPlan.firstRound(stock: stock, rng: &rng)
        XCTAssertEqual(items.count, 14 * 4 + 12)
        XCTAssertEqual(items.filter(\.isPseudo).count, 12)
        XCTAssertFalse(items[0].isPseudo, "nie als erstes Item")
        for index in 1..<items.count { XCTAssertFalse(items[index].isPseudo && items[index - 1].isPseudo, "zwei Pseudowörter bei \(index)") }
        for band in 0..<14 { XCTAssertEqual(items.filter { $0.band == band }.count, 4) }
        XCTAssertEqual(Set(items.map(\.text)).count, items.count)
    }

    func testSecondRoundIsAdaptiveAroundTheEdge() {
        let stock = LotFixture.stock()
        var rng = Plumb64(seed: 6)
        let first = SoundingPlan.firstRound(stock: stock, rng: &rng)
        // Proband kennt die Bänder 0–7 sicher, ab 8 nichts → Kante um Band 7/8.
        let answers = first.map { SoundingAnswer(item: $0, known: ($0.band ?? 99) <= 7) }
        let edgeBand = SoundingPlan.roughEdgeBand(stock: stock, answers: answers)
        XCTAssertTrue((7...8).contains(edgeBand), "Kante \(edgeBand)")
        let second = SoundingPlan.secondRound(stock: stock, after: answers, precise: false, rng: &rng)
        XCTAssertEqual(second.filter { !$0.isPseudo }.count, 30)
        XCTAssertEqual(second.filter(\.isPseudo).count, 8)
        let window = Set(SoundingPlan.edgeWindow(center: edgeBand, bandCount: 14))
        XCTAssertTrue(second.compactMap(\.band).allSatisfy { window.contains($0) })
        XCTAssertTrue(Set(second.map(\.text)).isDisjoint(with: Set(first.map(\.text))), "keine Wiederholung aus Runde 1")
        XCTAssertFalse(second[0].isPseudo)
        let precise = SoundingPlan.secondRound(stock: stock, after: answers, precise: true, rng: &rng)
        XCTAssertEqual(precise.filter { !$0.isPseudo }.count, 60)
        XCTAssertEqual(precise.filter(\.isPseudo).count, 16)
        XCTAssertEqual(first.count + second.count, 106)
    }

    func testEdgeWindowShiftsInsideAtTheBorders() {
        XCTAssertEqual(SoundingPlan.edgeWindow(center: 0, bandCount: 14), [0, 1, 2, 3, 4])
        XCTAssertEqual(SoundingPlan.edgeWindow(center: 13, bandCount: 14), [9, 10, 11, 12, 13])
        XCTAssertEqual(SoundingPlan.edgeWindow(center: 6, bandCount: 14), [4, 5, 6, 7, 8])
        XCTAssertEqual(SoundingPlan.edgeWindow(center: 1, bandCount: 3), [0, 1, 2])
    }

    // MARK: Duell-Code

    func testDuelTicketRoundTrip() {
        for (index, seed) in [UInt32(0), 1, 0xDEAD_BEEF, UInt32.max].enumerated() {
            let ticket = DuelTicket(role: index % 2 == 0 ? .challenge : .reply, world: index < 2 ? .de : .en,
                                    seed: seed, score: index * 3, seconds: 37 + index * 20)
            let code = ticket.code
            XCTAssertTrue(code.hasPrefix("L-"))
            XCTAssertEqual(code.count, 16)
            XCTAssertEqual(DuelTicket.parse(code), ticket)
            XCTAssertEqual(DuelTicket.parse(code.lowercased().replacingOccurrences(of: "-", with: " ")), ticket)
            XCTAssertEqual(DuelTicket.parse(ticket.compact), ticket)
            XCTAssertEqual(DuelTicket.find(in: "https://fuatapp.github.io/appsjedewoche-legal/wortlot/d.html?c=" + code), ticket)
            XCTAssertEqual(DuelTicket.find(in: "wortlot://d/" + code), ticket)
            XCTAssertEqual(DuelTicket.find(in: "Schaffst du mehr? Code " + code + " !"), ticket)
        }
        XCTAssertEqual(DuelTicket(role: .challenge, world: .de, seed: 9, score: 7, seconds: 37).seconds, 40)
    }

    func testDuelTicketRejectsEveryTypo() {
        let ticket = DuelTicket(role: .challenge, world: .en, seed: 0x1234_5678, score: 8, seconds: 70)
        let compact = Array(ticket.compact)
        let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
        for position in compact.indices {
            for symbol in alphabet where symbol != compact[position] {
                var broken = compact
                broken[position] = symbol
                XCTAssertNil(DuelTicket.parse(String(broken)), "Tippfehler an Stelle \(position) nicht erkannt")
            }
        }
        var swapped = compact
        if let index = swapped.indices.dropLast().first(where: { swapped[$0] != swapped[$0 + 1] }) {
            swapped.swapAt(index, index + 1)
            XCTAssertNil(DuelTicket.parse(String(swapped)))
        }
        XCTAssertNil(DuelTicket.parse("L-1234"))
        XCTAssertNil(DuelTicket.parse("hallo"))
    }

    func testSameCodeGivesSameQuestions() {
        let entries = LotFixture.gloss()
        let ticket = DuelTicket(role: .challenge, world: .de, seed: 4_242, score: 6, seconds: 80)
        guard let back = DuelTicket.parse(ticket.code) else { return XCTFail("Code nicht lesbar") }
        let mine = DuelDeck.questions(seed: ticket.seed, world: ticket.world, entries: entries)
        let theirs = DuelDeck.questions(seed: back.seed, world: back.world, entries: entries.shuffled())
        XCTAssertEqual(mine.count, 10)
        XCTAssertEqual(mine, theirs)
        for question in mine {
            XCTAssertEqual(question.options.count, 4)
            XCTAssertEqual(Set(question.options).count, 4)
            guard let target = entries.first(where: { $0.id == question.entryID }) else { return XCTFail("Eintrag fehlt") }
            XCTAssertTrue(target.safe)
            XCTAssertEqual(question.options[question.answerIndex], target.def)
        }
        let ranks = mine.compactMap { question in entries.first { $0.id == question.entryID }?.rank }
        XCTAssertEqual(ranks, ranks.sorted(), "gemischte Ränge von leicht nach schwer")
        XCTAssertNotEqual(mine, DuelDeck.questions(seed: 4_243, world: .de, entries: entries))
    }

    // MARK: Stamm-Schutz

    func testStemGuardFindsGiveaways() {
        let giveaways = [("dramatisch", "zum Drama gehörend"), ("geometric", "Of or relating to geometry."),
                         ("Arrangeur", "Person, die etwas arrangiert"), ("abgrenzen", "eine Grenze ziehen"),
                         ("miscalculate", "To calculate incorrectly."), ("Dementi", "etwas DEMENTIEREN"), ("Café", "eine Art Cafe")]
        for (head, text) in giveaways { XCTAssertTrue(StemGuard.reveals(head, in: text), "\(head) in „\(text)“") }
        let fair = [("Nation", "eine Operation durchführen"), ("Komposition", "ein fauler Kompromiss"),
                    ("Trick", "ein Kunstgriff am Rande der Legalität"), ("lakonisch", "kurz und treffend"),
                    ("Uhr", "Gerät, das die Zeit anzeigt"), ("ephemeral", "Lasting for only a moment.")]
        for (head, text) in fair { XCTAssertFalse(StemGuard.reveals(head, in: text), "\(head) in „\(text)“") }
    }

    func testStemGuardMasksOnlyTheGiveaway() {
        XCTAssertEqual(StemGuard.masked("sich auf ein Drama beziehend, zum Drama gehörend", hiding: "dramatisch"),
                       "sich auf ein … beziehend, zum … gehörend")
        XCTAssertEqual(StemGuard.masked("kurz und treffend", hiding: "lakonisch"), "kurz und treffend")
    }

    func testQuizzesNeverGiveTheStemAway() {
        var entries = LotFixture.gloss()
        entries.insert(GlossEntry(id: "x1", w: "dramatisch", rank: 3_001, pos: "adj", def: "zum Drama gehörend"), at: 0)
        entries.insert(GlossEntry(id: "x2", w: "arrangieren", rank: 3_002, pos: "verb", def: "arrangieren",
                                  ex: "Sie arrangiert Blumen im Fenster."), at: 1)
        XCTAssertFalse(DuelDeck.supply(entries).contains { $0.id == "x1" || $0.id == "x2" })
        let evening = GlossQuiz.evening([entries[0], entries[1]], pool: entries, seed: 1)
        XCTAssertEqual(evening[0].prompt, "zum … gehörend", "Zielwort bleibt, Stamm ausgeblendet")
        XCTAssertEqual(evening[1].prompt, "Sie … Blumen im Fenster.", "Bedeutung leer → Beispiel")
        XCTAssertEqual(evening[0].options[evening[0].answerIndex], "dramatisch")
    }

    // MARK: Wiederholung

    func testRecallBoxesSpacing() {
        var deck = RecallBoxes()
        deck.enroll("a", day: 100)
        XCTAssertEqual(deck.cards["a"]?.box, 0)
        XCTAssertEqual(deck.cards["a"]?.dueDay, 101)
        XCTAssertTrue(deck.due(on: 100).isEmpty)
        deck.grade("a", correct: true, day: 100)
        XCTAssertEqual(deck.cards["a"]?.box, 0, "nicht fällig → keine Planwirkung")
        let expected = [(1, 103), (2, 107), (3, 115), (4, 131), (5, 163), (5, 195)]
        var day = 101
        for (box, due) in expected {
            deck.grade("a", correct: true, day: day)
            XCTAssertEqual(deck.cards["a"]?.box, box)
            XCTAssertEqual(deck.cards["a"]?.dueDay, due)
            day = due
        }
        XCTAssertEqual(deck.seatedCount, 1)
        deck.grade("a", correct: false, day: day)
        XCTAssertEqual(deck.cards["a"]?.box, 1)
        XCTAssertEqual(deck.cards["a"]?.dueDay, day + 2)
        XCTAssertEqual(deck.seatedCount, 0)
        XCTAssertEqual(RecallBoxes.spacing, [1, 2, 4, 8, 16, 32])
    }

    // MARK: Tageswörter

    func testDailyWordsComeFromWindowBehindTheEdge() {
        let entries = LotFixture.gloss()
        let edge = 12_000
        let window = BeyondEdge.window(edge: edge)
        XCTAssertEqual(window.lowerBound, 9_600)
        XCTAssertEqual(window.upperBound, 30_000)
        let picks = BeyondEdge.pick(entries, edge: edge, count: 10, day: 20_500, salt: 77, skipping: [], knownHeads: [])
        XCTAssertEqual(picks.count, 10)
        XCTAssertTrue(picks.allSatisfy { window.contains($0.rank) && $0.safe })
        XCTAssertEqual(picks, BeyondEdge.pick(entries, edge: edge, count: 10, day: 20_500, salt: 77, skipping: [], knownHeads: []))
        XCTAssertNotEqual(picks, BeyondEdge.pick(entries, edge: edge, count: 10, day: 20_501, salt: 77, skipping: [], knownHeads: []))
        XCTAssertNotEqual(picks, BeyondEdge.pick(entries, edge: edge, count: 10, day: 20_500, salt: 78, skipping: [], knownHeads: []))
        let ahead = BeyondEdge.aheadCount(entries, edge: edge, skipping: [], knownHeads: [])
        XCTAssertEqual(ahead, entries.filter { $0.safe && (12_000...30_000).contains($0.rank) }.count, "nur Wörter hinter der Kante")
        let learned = Set(picks.map(\.id))
        let known: Set<String> = [entries[100].headKey]
        let next = BeyondEdge.pick(entries, edge: edge, count: 10, day: 20_500, salt: 77, skipping: learned, knownHeads: known)
        XCTAssertTrue(Set(next.map(\.id)).isDisjoint(with: learned))
        XCTAssertFalse(next.contains { $0.headKey == entries[100].headKey })
        // Fenster zu klein → wird geweitet statt leer zu bleiben.
        XCTAssertEqual(BeyondEdge.pick(entries, edge: 59_000, count: 5, day: 1, salt: 1, skipping: [], knownHeads: []).count, 5)
    }

    func testPaceSum() {
        let pace = PaceSum(ahead: 3_104)
        XCTAssertEqual(pace.roundedAhead, 3_100)
        XCTAssertEqual(pace.daysAtOne, 3_104)
        XCTAssertEqual(pace.daysAtTen, 311)
        XCTAssertEqual(pace.yearsAtOne, 8.5, accuracy: 0.05)
        XCTAssertEqual(pace.monthsAtTen, 10.2, accuracy: 0.1)
    }

    func testLotDayRoundTripAndSlipRotation() {
        let day = LotDay.number(of: Date())
        XCTAssertEqual(LotDay.number(of: LotDay.date(of: day)), day)
        let slip = LotSlip(world: .de, edgeRank: 20_000, days: [SlipDay(day: 10, ids: ["a", "b", "c"]), SlipDay(day: 11, ids: ["d"])],
                           rotates: true)
        XCTAssertEqual(slip.wordID(day: 10, hour: 0), "a")
        XCTAssertEqual(slip.wordID(day: 10, hour: 9), "b")
        XCTAssertEqual(slip.wordID(day: 10, hour: 23), "c")
        XCTAssertEqual(slip.wordID(day: 12, hour: 5), "d", "hinter dem Plan gilt der letzte Tag")
        var fixed = slip
        fixed.rotates = false
        XCTAssertEqual(fixed.wordID(day: 10, hour: 23), "a")
        let data = try? JSONEncoder().encode(slip)
        XCTAssertEqual(data.flatMap { try? JSONDecoder().decode(LotSlip.self, from: $0) }, slip)
    }

    func testEveningQuestionsUseSameKindDistractors() {
        let entries = LotFixture.gloss()
        let targets = Array(entries[10..<13])
        let questions = GlossQuiz.evening(targets, pool: entries, seed: 3)
        XCTAssertEqual(questions.count, 3)
        for (question, target) in zip(questions, targets) {
            XCTAssertEqual(question.prompt, target.def)
            XCTAssertEqual(question.options[question.answerIndex], target.w)
            let kinds = question.options.compactMap { word in entries.first { $0.w == word }?.pos }
            XCTAssertTrue(kinds.allSatisfy { $0 == target.pos })
        }
    }
}
