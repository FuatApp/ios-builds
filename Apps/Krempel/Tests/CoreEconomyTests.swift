import XCTest
import KrempelCore

final class CoreEconomyTests: XCTestCase {
    private let c = CoreFixture.catalog

    // MARK: Miete

    func testRentPerActAndEndless() {
        XCTAssertEqual(Economy.rent(act: 1, difficulty: 1, curios: [], catalog: c), 120)
        XCTAssertEqual(Economy.rent(act: 2, difficulty: 1, curios: [], catalog: c), 450)
        XCTAssertEqual(Economy.rent(act: 3, difficulty: 1, curios: [], catalog: c), 1400)
        XCTAssertEqual(Economy.rent(act: 4, difficulty: 1, curios: [], catalog: c), 3080)
        XCTAssertEqual(Economy.rent(act: 5, difficulty: 1, curios: [], catalog: c), 6776)
    }

    func testRentDifficultyAndLease() {
        XCTAssertEqual(Economy.rent(act: 1, difficulty: 3, curios: [], catalog: c), 148)
        XCTAssertEqual(Economy.rent(act: 1, difficulty: 10, curios: [], catalog: c), 249)
        XCTAssertEqual(Economy.rent(act: 2, difficulty: 2, curios: [], catalog: c), 504)
        XCTAssertEqual(Economy.rent(act: 1, difficulty: 1, curios: ["lease"], catalog: c), 108)
        XCTAssertEqual(Economy.rent(act: 1, difficulty: 3, curios: ["lease"], catalog: c), 133)
    }

    func testScale() {
        XCTAssertEqual(Economy.scale([100, 200, 400], endlessPct: 180, act: 1), 100)
        XCTAssertEqual(Economy.scale([100, 200, 400], endlessPct: 180, act: 3), 400)
        XCTAssertEqual(Economy.scale([100, 200, 400], endlessPct: 180, act: 4), 720)
        XCTAssertEqual(Economy.scale([100, 200, 400], endlessPct: 180, act: 5), 1296)
    }

    // MARK: Preise

    func testCratePrices() {
        let cellar = c.crate("cellar")
        XCTAssertEqual(Economy.cratePrice(cellar, act: 1, curios: [], catalog: c), 14)
        XCTAssertEqual(Economy.cratePrice(cellar, act: 2, curios: [], catalog: c), 28)
        XCTAssertEqual(Economy.cratePrice(cellar, act: 3, curios: [], catalog: c), 56)
        XCTAssertEqual(Economy.cratePrice(cellar, act: 4, curios: [], catalog: c), 100)
        XCTAssertEqual(Economy.cratePrice(cellar, act: 1, curios: ["coupon"], catalog: c), 11)
        XCTAssertEqual(Economy.cratePrice(c.crate("atelier"), act: 3, curios: [], catalog: c), 320)
    }

    func testCurioPrices() {
        let loupe = c.curio("loupe")
        XCTAssertEqual(Economy.curioPrice(loupe, act: 1, catalog: c), 45)
        XCTAssertEqual(Economy.curioPrice(loupe, act: 2, catalog: c), 67)
        XCTAssertEqual(Economy.curioPrice(loupe, act: 3, catalog: c), 99)
        XCTAssertEqual(Economy.curioPrice(loupe, act: 4, catalog: c), 128)
    }

    func testCrateExtraInterestSaleFlat() {
        XCTAssertEqual(Economy.crateItemCount(c.crate("cellar"), curios: [], catalog: c), 3)
        XCTAssertEqual(Economy.crateItemCount(c.crate("cellar"), curios: ["cratecutter"], catalog: c), 4)
        XCTAssertEqual(Economy.cashAfterInterest(cash: 100, curios: ["ledger"], catalog: c), 110)
        XCTAssertEqual(Economy.cashAfterInterest(cash: 500, curios: ["ledger"], catalog: c), 530)
        XCTAssertEqual(Economy.cashAfterInterest(cash: 500, curios: [], catalog: c), 500)
        XCTAssertEqual(Economy.saleFlat(curios: ["tin"], catalog: c), 2)
    }

    // MARK: Feilschen

    func testHaggleValues() {
        let student = c.customer("student")
        XCTAssertEqual(HaggleModel.offer(value: 30, budget: 20, customer: student), 14)
        XCTAssertEqual(HaggleModel.walkChance(value: 30, budget: 20, customer: student, curios: [], catalog: c), 85)
        XCTAssertEqual(HaggleModel.offer(value: 10, budget: 20, customer: student), 7)
        XCTAssertEqual(HaggleModel.walkChance(value: 10, budget: 20, customer: student, curios: [], catalog: c), 35)
        XCTAssertEqual(HaggleModel.walkChance(value: 30, budget: 20, customer: student, curios: ["hagglebook"], catalog: c), 70)
        XCTAssertEqual(HaggleModel.walkChance(value: 100, budget: 10, customer: student, curios: [], catalog: c), 95)
        let tourist = c.customer("tourist")
        XCTAssertEqual(HaggleModel.walkChance(value: 5, budget: 50, customer: tourist, curios: [], catalog: c), 15)
        XCTAssertEqual(HaggleModel.walkChance(value: 5, budget: 50, customer: tourist, curios: ["hagglebook"], catalog: c), 5)
        XCTAssertEqual(HaggleModel.offer(value: 1, budget: 1, customer: c.customer("bargainer")), 1)
    }

    // MARK: Versteigerung

    func testAuctionChanceExact() {
        XCTAssertEqual(HaggleModel.auctionWinChance(bid: 5, low: 10, high: 19), 0)
        XCTAssertEqual(HaggleModel.auctionWinChance(bid: 10, low: 10, high: 19), 0)
        XCTAssertEqual(HaggleModel.auctionWinChance(bid: 11, low: 10, high: 19), 10)
        XCTAssertEqual(HaggleModel.auctionWinChance(bid: 15, low: 10, high: 19), 50)
        XCTAssertEqual(HaggleModel.auctionWinChance(bid: 20, low: 10, high: 19), 100)
        XCTAssertEqual(HaggleModel.auctionWinChance(bid: 99, low: 10, high: 19), 100)
        XCTAssertEqual(HaggleModel.auctionWinChance(bid: 7, low: 7, high: 7), 0)
        XCTAssertEqual(HaggleModel.auctionWinChance(bid: 8, low: 7, high: 7), 100)
        // Angezeigte Chance = Anteil der Gegenbieter-Limits, die das Gebot schlägt.
        for (lo, hi) in [(10, 19), (3, 7), (0, 0), (12, 22)] {
            let span = hi - lo + 1
            for bid in 1...30 {
                let wins = (lo...hi).filter { bid > $0 }.count
                XCTAssertEqual(HaggleModel.auctionWinChance(bid: bid, low: lo, high: hi), wins * 100 / span)
            }
        }
    }

    func testRivalRange() {
        let r = HaggleModel.rivalRange(value: 20, curios: [], catalog: c)
        XCTAssertEqual(r.low, 12)
        XCTAssertEqual(r.high, 22)
        let g = HaggleModel.rivalRange(value: 20, curios: ["gavel"], catalog: c)
        XCTAssertEqual(g.low, 10)
        XCTAssertEqual(g.high, 18)
    }

    // MARK: Kundschaft

    func testCustomerCount() {
        func n(_ w: String, _ curios: [String] = [], _ ups: [String] = []) -> Int {
            MarketModel.customerCount(weatherId: w, curios: curios, upgrades: ups, catalog: c)
        }
        XCTAssertEqual(n("cloudy"), 7)
        XCTAssertEqual(n("sun"), 9)
        XCTAssertEqual(n("rain"), 4)
        XCTAssertEqual(n("frost"), 7)
        XCTAssertEqual(n("rain", ["umbrella"]), 7)
        XCTAssertEqual(n("rain", [], ["awning"]), 6)
        XCTAssertEqual(n("rain", ["umbrella"], ["awning"]), 7)
        XCTAssertEqual(n("sun", ["bell"]), 11)
        XCTAssertEqual(n("sun", ["sunhat"]), 11)
        XCTAssertEqual(n("cloudy", ["sunhat"]), 7)
        XCTAssertEqual(n("cloudy", [], ["lights"]), 8)
    }

    func testBudget() {
        func b(_ raw: Int, _ k: Int = 3, _ w: String = "cloudy", _ curios: [String] = [], act: Int = 1) -> Int {
            MarketModel.budget(raw: raw, visitIndex: k, act: act, weatherId: w, curios: curios, catalog: c)
        }
        XCTAssertEqual(b(20), 20)
        XCTAssertEqual(b(20, act: 2), 40)
        XCTAssertEqual(b(20, act: 4), 144)
        XCTAssertEqual(b(20, 3, "frost"), 16)
        XCTAssertEqual(b(20, 3, "frost", ["thermos"]), 20)
        XCTAssertEqual(b(20, 3, "cloudy", ["businesscard"]), 24)
        XCTAssertEqual(b(20, 0, "cloudy", ["earlybird"]), 30)
        XCTAssertEqual(b(20, 1, "cloudy", ["earlybird"]), 30)
        XCTAssertEqual(b(20, 2, "cloudy", ["earlybird"]), 20)
        XCTAssertEqual(b(20, 1, "cloudy", ["earlybird", "businesscard"]), 36)
        XCTAssertEqual(b(1, 3, "frost"), 1)
    }

    func testQuoteTargetAndFirstFullPay() {
        let board = CoreFixture.board([4: ("vinyl.single", .good), 6: ("vinyl.firstpress", .good)])
        func q(_ index: Int, _ wish: Tag?, _ budget: Int, _ curios: [String] = []) -> VisitQuote {
            MarketModel.quote(visit: Visit(index: index, customerId: "student", wish: wish, budget: budget),
                              board: board, act: 1, curios: curios, catalog: c)
        }
        XCTAssertEqual(q(1, nil, 20).cell, 4)
        XCTAssertEqual(q(1, nil, 40).cell, 6)
        XCTAssertEqual(q(1, nil, 2).cell, 4)
        XCTAssertEqual(q(1, .vinyl, 2).cell, 6)
        XCTAssertNil(q(1, .books, 50).cell)
        XCTAssertFalse(q(1, .books, 50, ["regular"]).paysFull)

        let s = q(1, .vinyl, 20)
        XCTAssertEqual(s.value, 30)
        XCTAssertEqual(s.ask, 30)
        XCTAssertEqual(s.offer, 14)
        XCTAssertEqual(s.walk, 85)
        XCTAssertEqual(s.uid, 7)
        XCTAssertFalse(s.paysFull)

        XCTAssertTrue(q(0, .vinyl, 20, ["regular"]).paysFull)
        XCTAssertFalse(q(1, .vinyl, 20, ["regular"]).paysFull)
        XCTAssertFalse(q(0, .vinyl, 20).paysFull)
    }
}
