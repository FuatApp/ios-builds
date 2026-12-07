import XCTest
import KrempelCore

final class CoreRunTests: XCTestCase {
    private let c = CoreFixture.catalog

    private func newRun(seed: UInt64 = 42, pro: Bool = true, merchant: String = "hilde",
                        upgrades: [String] = [], daily: Bool = false) -> RunState {
        RunState.new(merchant: merchant, difficulty: 1, seed: seed, daily: daily, pro: pro, upgrades: upgrades, catalog: c)
    }

    // MARK: Start

    func testNewRunStartsShoppingDayOne() {
        let r = newRun()
        XCTAssertEqual(r.phase, .shopping)
        XCTAssertNil(r.outcome)
        XCTAssertEqual(r.act, 1)
        XCTAssertEqual(r.day, 1)
        XCTAssertEqual(r.cash, 50)
        XCTAssertEqual(r.board.count, 12)
        XCTAssertTrue(r.board.allSatisfy { $0 == nil })
        XCTAssertEqual(r.offers.count, 3)
        XCTAssertNotNil(r.auction)
        XCTAssertFalse(r.weatherId.isEmpty)
        XCTAssertEqual(r.rentDue(catalog: c), 120)
        XCTAssertEqual(r.daysLeftInAct, 4)
        XCTAssertFalse(r.isDayFour)
        for o in r.offers { XCTAssertTrue(c.cratePool(act: 1).contains { $0.id == o.crateId }) }
    }

    func testMerchantsAndUpgradesAtStart() {
        XCTAssertEqual(newRun(upgrades: ["cashbox"]).cash, 65)
        let kalle = newRun(merchant: "kalle")
        XCTAssertEqual(kalle.cash, 40)
        XCTAssertEqual(kalle.curios, ["turntable"])
        XCTAssertEqual(newRun(merchant: "mira").curios, ["earlybird"])
    }

    func testDailyRunIsFair() {
        let d = RunState.new(merchant: "kalle", difficulty: 7, seed: 20_261_207, daily: true, pro: true,
                             upgrades: ["cashbox", "lights"], catalog: c)
        XCTAssertEqual(d.merchantId, "hilde")
        XCTAssertEqual(d.difficulty, 1)
        XCTAssertEqual(d.upgrades, [])
        XCTAssertEqual(d.cash, 50)
        XCTAssertTrue(d.daily)
    }

    // MARK: Determinismus

    func testSameSeedSameState() {
        for seed: UInt64 in [1, 2, 42, 20_261_207] {
            var a = newRun(seed: seed)
            var b = newRun(seed: seed)
            XCTAssertEqual(a, b)
            for _ in 0..<12 {
                AutoPlayer.greedyDay(&a, catalog: c)
                AutoPlayer.greedyDay(&b, catalog: c)
                XCTAssertEqual(a, b, "seed \(seed)")
            }
        }
    }

    func testDifferentSeedsDiffer() {
        var a = newRun(seed: 1)
        var b = newRun(seed: 2)
        AutoPlayer.greedyDay(&a, catalog: c)
        AutoPlayer.greedyDay(&b, catalog: c)
        XCTAssertNotEqual(a, b)
    }

    // MARK: Speichern

    func testSaveLoadRoundTrip() throws {
        let dir = CoreFixture.tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = SaveStore(directory: dir)
        XCTAssertNil(store.loadRun())
        XCTAssertEqual(store.loadMeta(), MetaState())

        var run = newRun(seed: 9, merchant: "kalle")
        for _ in 0..<3 { AutoPlayer.greedyDay(&run, catalog: c) }
        run.finishShopping()
        run.autoArrange(catalog: c)
        run.openMarket(catalog: c)
        try store.saveRun(run)
        let loaded = try XCTUnwrap(store.loadRun())
        XCTAssertEqual(loaded, run)

        // Weiterspielen nach dem Laden ergibt denselben Zustand.
        var x = run, y = loaded
        while x.currentQuote(catalog: c) != nil { _ = x.respond(.insist, catalog: c); _ = y.respond(.insist, catalog: c) }
        XCTAssertEqual(x, y)

        var meta = MetaState()
        meta.stamp(["vinyl.single", "toys.top"])
        meta.record(run: run)
        try store.saveMeta(meta)
        XCTAssertEqual(store.loadMeta(), meta)

        try store.saveRun(nil)
        XCTAssertNil(store.loadRun())
    }

    // MARK: Gratis-Pool und Paywall

    func testFreeRunsStayInFreePoolAndEndAfterActOne() {
        for seed in UInt64(1)...UInt64(40) {
            var run = newRun(seed: seed, pro: false)
            AutoPlayer.greedyRun(&run, catalog: c, stopAtSeasonWin: false, maxDays: 50)
            XCTAssertNotNil(run.outcome)
            XCTAssertTrue(run.outcome == .paywall || run.outcome == .evicted, "\(String(describing: run.outcome))")
            XCTAssertEqual(run.act, 1)
            XCTAssertFalse(run.seasonWon)
            for id in run.drainFound() { XCTAssertTrue(c.item(id).free, id) }
            for id in run.curios { XCTAssertTrue(c.curio(id).free, id) }
        }
    }

    func testFreeCurioShopOnlyFree() {
        var run = newRun(seed: 5, pro: false)
        run.finishShopping()
        run.openMarket(catalog: c)
        run.closeMarket(catalog: c)
        XCTAssertEqual(run.phase, .evening)
        XCTAssertEqual(run.curioShop.count, 3)
        XCTAssertEqual(Set(run.curioShop).count, 3)
        for id in run.curioShop { XCTAssertTrue(c.curio(id).free) }
    }

    func testPaywallAfterActOneExactly() {
        var run = newRun(seed: 3, pro: false)
        CoreFixture.toDayFourEvening(&run)
        XCTAssertEqual(run.phase, .evening)
        XCTAssertTrue(run.isDayFour)
        run.debugOverride(cash: run.rentDue(catalog: c), curios: [])
        run.endDay(catalog: c)
        XCTAssertEqual(run.outcome, .paywall)
        XCTAssertEqual(run.phase, .ended)
        XCTAssertEqual(run.act, 1)
        XCTAssertEqual(run.cash, 0)

        // Nach Pro-Kauf weiter in Akt 2.
        run.pro = true
        XCTAssertTrue(run.resumeAfterPaywall(catalog: c))
        XCTAssertNil(run.outcome)
        XCTAssertEqual(run.act, 2)
        XCTAssertEqual(run.day, 1)
        XCTAssertEqual(run.phase, .shopping)
    }

    // MARK: Miete / Räumung

    func testRentPaidMovesToNextAct() {
        var run = newRun(seed: 4)
        CoreFixture.toDayFourEvening(&run)
        run.debugOverride(cash: 125, curios: [])
        run.endDay(catalog: c)
        XCTAssertNil(run.outcome)
        XCTAssertEqual(run.act, 2)
        XCTAssertEqual(run.day, 1)
        XCTAssertEqual(run.cash, 5)
        XCTAssertEqual(run.phase, .shopping)
        XCTAssertEqual(run.rentDue(catalog: c), 450)
    }

    func testEvictionWhenRentShort() {
        var run = newRun(seed: 4)
        CoreFixture.toDayFourEvening(&run)
        run.debugOverride(cash: 119, curios: [])
        run.endDay(catalog: c)
        XCTAssertEqual(run.outcome, .evicted)
        XCTAssertEqual(run.phase, .ended)
        XCTAssertEqual(run.cash, 119)
        XCTAssertEqual(run.act, 1)
    }

    func testSeasonWonThenEndless() {
        var run = newRun(seed: 8)
        for _ in 1...3 {
            CoreFixture.toDayFourEvening(&run)
            run.debugOverride(cash: run.rentDue(catalog: c), curios: [])
            run.endDay(catalog: c)
            XCTAssertNil(run.outcome)
        }
        XCTAssertTrue(run.seasonWon)
        XCTAssertEqual(run.act, 4)
        XCTAssertEqual(run.rentDue(catalog: c), 3080)
        for o in run.offers { XCTAssertTrue(c.cratePool(act: 4).contains { $0.id == o.crateId }) }

        var meta = MetaState()
        CoreFixture.toDayFourEvening(&run)
        run.debugOverride(cash: 0)
        run.endDay(catalog: c)
        XCTAssertEqual(run.outcome, .evicted)
        meta.record(run: run)
        XCTAssertEqual(meta.wins, 1)
        XCTAssertEqual(meta.difficultyUnlocked, 2)
        XCTAssertEqual(meta.bestAct, 4)
    }

    // MARK: Einkauf

    func testBuyCrateStampsAndUids() throws {
        var run = newRun(seed: 12)
        let price = run.offers[0].price
        let got = try XCTUnwrap(run.buyCrate(at: 0, catalog: c))
        XCTAssertEqual(got.count, c.crate(run.offers[0].crateId).count)
        XCTAssertEqual(got.map { $0.uid }, Array(1...got.count))
        XCTAssertEqual(run.cash, 50 - price)
        XCTAssertTrue(run.offers[0].bought)
        XCTAssertNil(run.buyCrate(at: 0, catalog: c))
        XCTAssertEqual(run.lastUnpacked, got)
        XCTAssertEqual(run.stock, got)
        XCTAssertEqual(run.today.spent, price)
        for o in got { XCTAssertTrue(c.items.contains { $0.id == o.itemId }) }
        XCTAssertEqual(run.drainFound(), got.map { $0.itemId })
        XCTAssertEqual(run.drainFound(), [])
    }

    func testRerollOncePerDayKeepsBoughtOffers() {
        var run = newRun(seed: 13)
        _ = run.buyCrate(at: 0, catalog: c)
        let first = run.offers[0]
        XCTAssertTrue(run.rerollOffers(catalog: c))
        XCTAssertEqual(run.offers[0], first)
        XCTAssertEqual(run.offers.count, 3)
        XCTAssertFalse(run.rerollOffers(catalog: c))
    }

    func testAuctionResolutionMatchesRNG() throws {
        for seed in UInt64(1)...UInt64(30) {
            var run = newRun(seed: seed)
            let lot = try XCTUnwrap(run.auction)
            let item = c.item(lot.itemId)
            XCTAssertEqual(lot.value, BoardScorer.cellBase(item: item, condition: lot.condition, act: 1, curios: [], catalog: c))
            let range = HaggleModel.rivalRange(value: lot.value, curios: [], catalog: c)
            XCTAssertEqual(lot.low, range.low)
            XCTAssertEqual(lot.high, range.high)
            XCTAssertNotEqual(item.rarity, .common)

            XCTAssertNil(run.bid(0, catalog: c))
            XCTAssertNil(run.bid(run.cash + 1, catalog: c))
            let bid = max(1, min(run.cash, (lot.low + lot.high) / 2 + 1))
            XCTAssertEqual(run.auctionChance(bid: bid), HaggleModel.auctionWinChance(bid: bid, low: lot.low, high: lot.high))
            var probe = run.rng
            let limit = lot.low + probe.below(lot.high - lot.low + 1)
            let cash = run.cash
            let won = try XCTUnwrap(run.bid(bid, catalog: c))
            XCTAssertEqual(won, bid > limit)
            XCTAssertEqual(run.auction?.closed, true)
            XCTAssertEqual(run.auction?.won, won)
            if won {
                XCTAssertEqual(run.cash, cash - bid)
                XCTAssertEqual(run.stock.last?.itemId, lot.itemId)
                XCTAssertEqual(run.foundItemIds, [lot.itemId])
            } else {
                XCTAssertEqual(run.cash, cash)
                XCTAssertTrue(run.stock.isEmpty)
            }
            XCTAssertNil(run.bid(1, catalog: c))
        }
    }

    // MARK: Stand

    func testPlaceUnplaceSwap() {
        var run = newRun(seed: 12)
        guard let got = run.buyCrate(at: 0, catalog: c), got.count >= 2 else { return XCTFail("Kiste leer") }
        run.finishShopping()
        run.place(uid: got[0].uid, at: 0)
        run.place(uid: got[1].uid, at: 1)
        XCTAssertEqual(run.board[0]?.uid, got[0].uid)
        XCTAssertEqual(run.board[1]?.uid, got[1].uid)
        run.place(uid: got[0].uid, at: 1)
        XCTAssertEqual(run.board[1]?.uid, got[0].uid)
        XCTAssertEqual(run.board[0]?.uid, got[1].uid)
        run.unplace(cell: 0)
        XCTAssertNil(run.board[0])
        XCTAssertTrue(run.stock.contains { $0.uid == got[1].uid })
        XCTAssertEqual(run.preview(catalog: c).map { $0.cell }, [1])
    }

    func testAutoArrangeSortsByCellBase() {
        var run = newRun(seed: 21)
        for i in run.offers.indices { _ = run.buyCrate(at: i, catalog: c) }
        run.finishShopping()
        run.autoArrange(catalog: c)
        let placed = run.board.compactMap { $0 }
        let bases = placed.map { BoardScorer.cellBase(item: c.item($0.itemId), condition: $0.condition, act: 1, curios: [], catalog: c) }
        XCTAssertEqual(bases, bases.sorted(by: >))
        if let lowestOnBoard = bases.last {
            for o in run.stock {
                XCTAssertLessThanOrEqual(BoardScorer.cellBase(item: c.item(o.itemId), condition: o.condition, act: 1, curios: [], catalog: c), lowestOnBoard)
            }
        }
    }

    // MARK: Markt

    func testMarketVisitCountAndFirstFullPay() {
        var found = false
        for seed in UInt64(1)...UInt64(60) where !found {
            var run = newRun(seed: seed)
            _ = run.buyCrate(at: 0, catalog: c)
            run.debugOverride(curios: ["regular", "tin"])
            run.finishShopping()
            run.autoArrange(catalog: c)
            run.openMarket(catalog: c)
            XCTAssertEqual(run.phase, .market)
            XCTAssertEqual(run.visits.count, MarketModel.customerCount(weatherId: run.weatherId, curios: run.curios, upgrades: [], catalog: c))
            guard let q = run.currentQuote(catalog: c), q.cell != nil else { continue }
            XCTAssertTrue(q.paysFull)
            let rngBefore = run.rng
            let cash = run.cash
            let res = run.respond(.decline, catalog: c)
            XCTAssertTrue(res.sold)
            XCTAssertEqual(res.revenue, q.ask + 2)
            XCTAssertEqual(run.cash, cash + q.ask + 2)
            XCTAssertEqual(run.earned, q.ask + 2)
            XCTAssertEqual(run.rng, rngBefore, "firstFullPay zieht keinen Zufall")
            XCTAssertNil(run.board[q.cell!])
            if let q2 = run.currentQuote(catalog: c) { XCTAssertFalse(q2.paysFull) }
            found = true
        }
        XCTAssertTrue(found)
    }

    func testInsistUsesD100AgainstWalk() {
        var checked = 0
        for seed in UInt64(1)...UInt64(40) {
            var run = newRun(seed: seed)
            for i in run.offers.indices { _ = run.buyCrate(at: i, catalog: c) }
            run.finishShopping()
            run.autoArrange(catalog: c)
            run.openMarket(catalog: c)
            while let q = run.currentQuote(catalog: c) {
                if q.cell == nil { _ = run.respond(.insist, catalog: c); continue }
                var probe = run.rng
                let roll = probe.d100()
                let res = run.respond(.insist, catalog: c)
                XCTAssertEqual(res.sold, roll >= q.walk)
                XCTAssertEqual(res.walkedAway, roll < q.walk)
                if res.sold { XCTAssertEqual(res.revenue, q.ask) }
                checked += 1
            }
            run.closeMarket(catalog: c)
            XCTAssertEqual(run.phase, .evening)
            XCTAssertEqual(run.visitCursor, run.visits.count)
        }
        XCTAssertGreaterThan(checked, 0)
    }

    func testAcceptPaysOffer() {
        var run = newRun(seed: 17)
        for i in run.offers.indices { _ = run.buyCrate(at: i, catalog: c) }
        run.finishShopping()
        run.autoArrange(catalog: c)
        run.openMarket(catalog: c)
        while let q = run.currentQuote(catalog: c) {
            let cash = run.cash
            let res = run.respond(.accept, catalog: c)
            if q.cell != nil {
                XCTAssertTrue(res.sold)
                XCTAssertEqual(run.cash, cash + q.offer)
            } else {
                XCTAssertFalse(res.sold)
            }
        }
    }

    func testCurioBuyAndDiscard() {
        var run = newRun(seed: 6)
        run.finishShopping()
        run.openMarket(catalog: c)
        run.closeMarket(catalog: c)
        run.debugOverride(cash: 1000)
        let id = run.curioShop[0]
        let price = Economy.curioPrice(c.curio(id), act: 1, catalog: c)
        XCTAssertTrue(run.buyCurio(id, catalog: c))
        XCTAssertEqual(run.cash, 1000 - price)
        XCTAssertEqual(run.curios, [id])
        XCTAssertFalse(run.curioShop.contains(id))
        XCTAssertFalse(run.buyCurio(id, catalog: c))
        run.discardCurio(id)
        XCTAssertEqual(run.curios, [])
        run.endDay(catalog: c)
        XCTAssertEqual(run.day, 2)
        XCTAssertEqual(run.phase, .shopping)
    }

    func testAbandon() {
        var run = newRun()
        run.abandon()
        XCTAssertEqual(run.outcome, .abandoned)
        XCTAssertEqual(run.phase, .ended)
    }
}
