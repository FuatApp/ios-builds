import XCTest
import KrempelCore

final class CoreMetaTests: XCTestCase {
    private let c = CoreFixture.catalog

    func testDefaults() {
        let m = MetaState()
        XCTAssertTrue(m.stamps.isEmpty)
        XCTAssertEqual(m.runs, 0)
        XCTAssertEqual(m.difficultyUnlocked, 1)
        XCTAssertEqual(m.unlockedUpgrades(catalog: c), [])
    }

    func testUpgradesUnlockByStamps() {
        let ids = c.items.map { $0.id }
        var m = MetaState()
        m.stamp(Array(ids.prefix(14)))
        XCTAssertEqual(m.unlockedUpgrades(catalog: c), [])
        m.stamp(Array(ids.prefix(14)))   // doppelt zählt nicht
        XCTAssertEqual(m.stamps.count, 14)
        m.stamp([ids[14]])
        XCTAssertEqual(m.unlockedUpgrades(catalog: c), ["awning"])
        m.stamp(Array(ids.prefix(35)))
        XCTAssertEqual(m.unlockedUpgrades(catalog: c), ["awning", "cashbox"])
        m.stamp(Array(ids.prefix(54)))
        XCTAssertEqual(m.unlockedUpgrades(catalog: c), ["awning", "cashbox"])
        m.stamp(Array(ids.prefix(55)))
        XCTAssertEqual(m.unlockedUpgrades(catalog: c), ["awning", "cashbox", "lights"])
    }

    func testUpgradesTakeEffectNextRun() {
        let withAll = RunState.new(merchant: "hilde", difficulty: 1, seed: 1, daily: false, pro: true,
                                   upgrades: ["awning", "cashbox", "lights"], catalog: c)
        XCTAssertEqual(withAll.cash, 65)
        XCTAssertEqual(MarketModel.customerCount(weatherId: "cloudy", curios: [], upgrades: withAll.upgrades, catalog: c), 8)
        XCTAssertEqual(MarketModel.customerCount(weatherId: "rain", curios: [], upgrades: withAll.upgrades, catalog: c), 7)
    }

    func testRecordRun() {
        var run = RunState.new(merchant: "hilde", difficulty: 1, seed: 11, daily: false, pro: false, upgrades: [], catalog: c)
        AutoPlayer.greedyRun(&run, catalog: c, stopAtSeasonWin: false, maxDays: 50)
        var m = MetaState()
        m.record(run: run)
        XCTAssertEqual(m.runs, 1)
        XCTAssertEqual(m.wins, 0)
        XCTAssertEqual(m.difficultyUnlocked, 1)
        XCTAssertEqual(m.bestAct, 1)
        XCTAssertEqual(m.bestEarned, run.earned)
        XCTAssertEqual(m.stamps, Set(run.foundItemIds))
        XCTAssertTrue(m.dailyResults.isEmpty)
    }

    func testDailyKeepsBest() {
        var m = MetaState()
        var a = RunState.new(merchant: "hilde", difficulty: 1, seed: 20_261_207, daily: true, pro: true, upgrades: [], catalog: c)
        var b = a
        AutoPlayer.greedyDay(&a, catalog: c)
        AutoPlayer.greedyDay(&a, catalog: c)
        AutoPlayer.greedyDay(&b, catalog: c)
        let (hi, lo) = a.earned >= b.earned ? (a, b) : (b, a)
        m.record(run: hi)
        m.record(run: lo)
        XCTAssertEqual(m.dailyResults["20261207"]?.earned, hi.earned)
        XCTAssertEqual(m.dailyResults["20261207"]?.day, 20_261_207)
        XCTAssertEqual(m.runs, 2)
    }

    func testDailySeed() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let date = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 12)))
        XCTAssertEqual(MetaState.dailySeed(for: date, calendar: cal), 20_261_207)
        let jan = try XCTUnwrap(cal.date(from: DateComponents(year: 2027, month: 1, day: 3)))
        XCTAssertEqual(MetaState.dailySeed(for: jan, calendar: cal), 20_270_103)
    }
}
