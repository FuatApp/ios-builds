import XCTest
import SwiftUI
import LotCore
@testable import Wortlot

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
final class WortlotLayerTests: XCTestCase {
    private let complete = Inserat.Wiring(mode: "levelplay", appKey: "key", stripUnit: "unit")

    func testProNeverStartsTheAdSDK() {
        let engine = EngineDummy()
        let inserat = Inserat(wiring: complete, engine: engine)
        inserat.arrive(isPro: true, noticeSeen: true)
        inserat.arrive(isPro: true, noticeSeen: false)
        XCTAssertEqual(engine.ignitions, 0)
        XCTAssertFalse(inserat.noticeShown)
        XCTAssertNil(inserat.stripView(isPro: true))
    }

    func testNoticeComesBeforeTheSDK() {
        let engine = EngineDummy()
        let inserat = Inserat(wiring: complete, engine: engine)
        inserat.arrive(isPro: false, noticeSeen: false)
        XCTAssertTrue(inserat.noticeShown, "erst der eigene Hinweis")
        XCTAssertEqual(engine.ignitions, 0, "SDK startet nicht vor dem Hinweis")
        inserat.arrive(isPro: false, noticeSeen: true)
        XCTAssertEqual(engine.ignitions, 1)
        XCTAssertTrue(inserat.running)
        XCTAssertNotNil(inserat.stripView(isPro: false))
        XCTAssertNil(inserat.stripView(isPro: true), "Pro sieht kein Banner")
    }

    func testAdsStayOffWithoutKeysOrSDK() {
        let engine = EngineDummy()
        let off = Inserat(wiring: Inserat.Wiring(mode: "off", appKey: "key", stripUnit: "unit"), engine: engine)
        off.arrive(isPro: false, noticeSeen: true)
        let empty = Inserat(wiring: Inserat.Wiring(mode: "levelplay", appKey: "", stripUnit: "unit"), engine: engine)
        empty.arrive(isPro: false, noticeSeen: true)
        let muted = Inserat(muted: true)
        muted.arrive(isPro: false, noticeSeen: false)
        XCTAssertEqual(engine.ignitions, 0)
        XCTAssertFalse(muted.available)
        XCTAssertFalse(muted.noticeShown)
    }

    func testKasseShelfPricesMatchStoreKitFile() {
        let kasse = Kasse(pinnedPro: false)
        XCTAssertEqual(Kasse.shelfPrice[Kasse.yearly], Decimal(string: "29.99"))
        XCTAssertEqual(Kasse.shelfPrice[Kasse.lifetime], Decimal(string: "49.99"))
        XCTAssertTrue(kasse.displayPrice(Kasse.yearly).contains("29"))
        XCTAssertTrue(kasse.displayPrice(Kasse.lifetime).contains("49"))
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

    func testDeepLinksRoute() {
        let helm = Helm()
        helm.follow(URL(string: "wortlot://w/abc")!)
        XCTAssertEqual(helm.wordLink?.id, "abc")
        let code = DuelTicket(role: .challenge, world: .de, seed: 5, score: 7, seconds: 50).code
        helm.follow(URL(string: "wortlot://d/" + code)!)
        XCTAssertEqual(helm.tab, .duel)
        XCTAssertEqual(helm.incomingDuel, code)
    }

    func testStringsArePairedForEveryDepthStage() {
        for key in DepthWords.names + DepthWords.notes {
            XCTAssertNotEqual(Lingo.t(key), key, "fehlt: \(key)")
        }
    }
}
