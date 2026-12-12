import XCTest
import SwiftUI
import LotCore
@testable import Tiefwort

/// Attrappe statt LevelPlay: zählt Starts.
@MainActor
final class EngineDummy: InseratEngine {
    var ignitions = 0
    func ignite(appKey: String, tailored: Bool, ready: @escaping @MainActor (Bool) -> Void) {
        ignitions += 1
        ready(true)
    }
    func strip(unit: String) -> AnyView { AnyView(Color.clear) }
}

@MainActor
final class TiefwortLayerTests: XCTestCase {
    private let complete = Inserat.Wiring(mode: "levelplay", appKey: "key", stripUnit: "unit")

    func testProNeverStartsTheAdSDK() {
        let engine = EngineDummy()
        let inserat = Inserat(wiring: complete, engine: engine)
        inserat.arrive(isPro: true, settled: true, noticeSeen: true)
        inserat.arrive(isPro: true, settled: true, noticeSeen: false)
        XCTAssertEqual(engine.ignitions, 0)
        XCTAssertFalse(inserat.noticeShown)
        XCTAssertNil(inserat.stripView(isPro: true))
    }

    /// Kaltstart eines Pro-Kunden: Solange der Kaufstatus offen ist, weder Hinweis noch SDK.
    func testNoAdsBeforeThePurchaseStateIsKnown() {
        let kasse = Kasse(pinnedPro: false)
        XCTAssertFalse(kasse.settled)
        let engine = EngineDummy()
        let inserat = Inserat(wiring: complete, engine: engine)
        inserat.arrive(isPro: kasse.isPro, settled: kasse.settled, noticeSeen: true)
        inserat.arrive(isPro: kasse.isPro, settled: kasse.settled, noticeSeen: false)
        XCTAssertEqual(engine.ignitions, 0)
        XCTAssertFalse(inserat.noticeShown)
    }

    func testNoticeComesBeforeTheSDK() {
        let engine = EngineDummy()
        let inserat = Inserat(wiring: complete, engine: engine)
        inserat.arrive(isPro: false, settled: true, noticeSeen: false)
        XCTAssertTrue(inserat.noticeShown, "erst der eigene Hinweis")
        XCTAssertEqual(engine.ignitions, 0, "SDK startet nicht vor dem Hinweis")
        inserat.arrive(isPro: false, settled: true, noticeSeen: true)
        XCTAssertEqual(engine.ignitions, 1)
        XCTAssertTrue(inserat.running)
        XCTAssertNotNil(inserat.stripView(isPro: false))
        XCTAssertNil(inserat.stripView(isPro: true), "Pro sieht kein Banner")
    }

    func testAdsStayOffWithoutKeysOrSDK() {
        let engine = EngineDummy()
        let off = Inserat(wiring: Inserat.Wiring(mode: "off", appKey: "key", stripUnit: "unit"), engine: engine)
        off.arrive(isPro: false, settled: true, noticeSeen: true)
        let empty = Inserat(wiring: Inserat.Wiring(mode: "levelplay", appKey: "", stripUnit: "unit"), engine: engine)
        empty.arrive(isPro: false, settled: true, noticeSeen: true)
        let muted = Inserat(muted: true)
        muted.arrive(isPro: false, settled: true, noticeSeen: false)
        XCTAssertEqual(engine.ignitions, 0)
        XCTAssertFalse(muted.available)
        XCTAssertFalse(muted.noticeShown)
    }

    func testKasseShelfPricesMatchStoreKitFile() {
        let kasse = Kasse(pinnedPro: false, sample: true)
        XCTAssertEqual(Kasse.shelfPrice[Kasse.yearly], Decimal(string: "29.99"))
        XCTAssertEqual(Kasse.shelfPrice[Kasse.lifetime], Decimal(string: "49.99"))
        XCTAssertTrue(kasse.displayPrice(Kasse.yearly)?.contains("29") == true)
        XCTAssertTrue(kasse.displayPrice(Kasse.lifetime)?.contains("49") == true)
        XCTAssertFalse(kasse.isPro)
        XCTAssertTrue(Kasse(pinnedPro: true).isPro)
    }

    func testFreePlanIsOneWordProIsChoice() throws {
        let book = Logbook(shelf: WordShelf(bundle: Bundle(for: Logbook.self)), inMemory: true)
        XCTAssertEqual(book.perDay(pro: false), 1)
        XCTAssertEqual(book.perDay(pro: true), 3)
        guard let stock = book.shelf.stock(.de), !book.shelf.gloss(.de).isEmpty else {
            throw XCTSkip("Wortdaten noch nicht gebündelt")
        }
        let run = Showcase.simulate(stock: stock, edge: 20_000, seed: 4)
        book.record(answers: [], reading: run.reading, world: .de, precise: false)
        book.refreshPlan(pro: false)
        XCTAssertEqual(book.todayIDs(in: .de).count, 1)
        XCTAssertEqual(book.state.schedule["de"]?.count, Logbook.planAhead)
        let planned = book.state.schedule["de"]?.flatMap(\.ids) ?? []
        XCTAssertEqual(Set(planned).count, planned.count, "kein Wort doppelt geplant")
        XCTAssertTrue(book.boxes(in: .de).contains(book.todayIDs(in: .de)[0]), "Tageswort in der Wiederholung")
        book.setProPerDay(10, pro: true)
        XCTAssertEqual(book.todayIDs(in: .de).count, 10)
        XCTAssertNotNil(book.pace(in: .de))
    }

    /// Ohne Antwort des App Store: kein erfundener Preis, keine Gratiswoche.
    func testNoInventedPrices() {
        let kasse = Kasse(pinnedPro: false)
        XCTAssertNil(kasse.displayPrice(Kasse.yearly))
        XCTAssertNil(kasse.displayPrice(Kasse.lifetime))
        XCTAssertNil(kasse.monthlyShare())
        XCTAssertFalse(kasse.trialOffered)
    }

    /// Pro-Kunde startet die App neu: Der Kaufstatus ist kurz unbekannt (pro: false), die Tageswörter bleiben trotzdem gleich.
    func testColdStartKeepsTheDaysWords() throws {
        let book = Logbook(shelf: WordShelf(bundle: Bundle(for: Logbook.self)), inMemory: true)
        let stock = try XCTUnwrap(book.shelf.stock(.de))
        book.record(answers: [], reading: Showcase.simulate(stock: stock, edge: 20_000, seed: 4).reading, world: .de, precise: false)
        book.setProPerDay(10, pro: true)
        let words = book.todayIDs(in: .de)
        let learning = book.boxes(in: .de).ids
        XCTAssertEqual(words.count, 10)
        for _ in 0..<3 {
            book.refreshPlan(pro: false)
            book.refreshPlan(pro: true)
        }
        XCTAssertEqual(book.todayIDs(in: .de), words)
        XCTAssertEqual(book.boxes(in: .de).ids, learning, "kein zusätzliches Wort in der Wiederholung")
        XCTAssertEqual(book.state.schedule["de"]?.last?.ids.count, 10)
    }

    /// Gratis am ersten Tag: ein Wort gelernt, also eine Frage.
    func testEveningCountIsReal() throws {
        let book = Logbook(shelf: WordShelf(bundle: Bundle(for: Logbook.self)), inMemory: true)
        let stock = try XCTUnwrap(book.shelf.stock(.de))
        book.record(answers: [], reading: Showcase.simulate(stock: stock, edge: 20_000, seed: 4).reading, world: .de, precise: false)
        book.refreshPlan(pro: false)
        XCTAssertEqual(book.eveningIDs(in: .de, pro: false).count, 1)
    }

    /// Eigenen Code auf demselben Gerät nachspielen (so testet auch die App-Prüfung).
    func testReplayingMyOwnCodeKeepsMyResult() {
        let book = Logbook(shelf: WordShelf(bundle: Bundle(for: Logbook.self)), inMemory: true)
        _ = book.startDuel(seed: 9, world: .en, startedByMe: true)
        book.settleDuel(seed: 9, world: .en, score: 7, seconds: 60, against: nil)
        _ = book.startDuel(seed: 9, world: .en, startedByMe: false)
        book.settleDuel(seed: 9, world: .en, score: 3, seconds: 90, against: (score: 7, seconds: 64))
        XCTAssertEqual(book.duel(seed: 9, world: .en)?.myScore, 7)
        XCTAssertNil(book.duel(seed: 9, world: .en)?.theirScore)
        _ = book.startDuel(seed: 10, world: .en, startedByMe: false)
        book.settleDuel(seed: 10, world: .en, score: 5, seconds: 70, against: (score: 8, seconds: 40))
        XCTAssertEqual(book.duel(seed: 10, world: .en)?.myScore, 5)
        XCTAssertEqual(book.duel(seed: 10, world: .en)?.theirScore, 8)
    }

    /// Die Codes aus der Notiz für die App-Prüfung müssen funktionieren.
    func testReviewNoteCodesWork() {
        XCTAssertEqual(DuelTicket.parse("L-8AGQ-1DF7-GBQZ"), DuelTicket(role: .challenge, world: .de, seed: 0x2A17_0B5E, score: 7, seconds: 64))
        XCTAssertEqual(DuelTicket.parse("L-AAGQ-1DF7-GTTZ"), DuelTicket(role: .challenge, world: .en, seed: 0x2A17_0B5E, score: 7, seconds: 64))
    }

    func testOpenWordFilesAreBundled() {
        XCTAssertEqual(WordShelf(bundle: Bundle(for: Logbook.self)).openWordFiles.count, 5)
    }

    func testDeepLinksRoute() {
        let helm = Helm()
        helm.follow(URL(string: "tiefwort://w/abc")!)
        XCTAssertEqual(helm.wordLink?.id, "abc")
        let code = DuelTicket(role: .challenge, world: .de, seed: 5, score: 7, seconds: 50).code
        helm.follow(URL(string: "tiefwort://d/" + code)!)
        XCTAssertEqual(helm.tab, .duel)
        XCTAssertEqual(helm.incomingDuel, code)
    }

    func testStringsArePairedForEveryDepthStage() {
        for key in DepthWords.names + DepthWords.notes {
            XCTAssertNotEqual(Lingo.t(key), key, "fehlt: \(key)")
        }
    }
}
