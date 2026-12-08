import XCTest
import KrempelCore
@testable import Krempel

/// Kauf-/Paywall-Regeln, Startschalter und der Spielablauf der App-Schicht (Autosave, Stempel, Freischalt-Karte).
@MainActor
final class AppUnlockTests: XCTestCase {
    private let catalog = Catalog.shared

    private func automatedSession(extra: [String] = []) -> GameSession {
        let switches = LaunchSwitches(arguments: ["-krempelUITest", "-krempelSeed", "7"] + extra, environment: [:])
        let prefs = KrempelPrefs(store: UserDefaults(suiteName: "krempel.tests.prefs.\(UUID().uuidString)") ?? .standard)
        return GameSession(catalog: catalog, switches: switches, feedback: Feedback(prefs: prefs, silent: true))
    }

    // MARK: Gratis vs. Pro

    func testFreeOnlyHasFreeMerchants() {
        for merchant in catalog.merchants {
            XCTAssertEqual(UnlockRules.merchantOpen(merchant, pro: false), merchant.free, merchant.id)
            XCTAssertTrue(UnlockRules.merchantOpen(merchant, pro: true), merchant.id)
        }
        XCTAssertTrue(catalog.merchants.contains { $0.id == "hilde" && $0.free })
    }

    func testDailyAndDifficultyArePro() {
        XCTAssertFalse(UnlockRules.dailyOpen(pro: false))
        XCTAssertTrue(UnlockRules.dailyOpen(pro: true))
        XCTAssertEqual(UnlockRules.difficulties(pro: false, unlocked: 7), 1 ... 1)
        XCTAssertEqual(UnlockRules.difficulties(pro: true, unlocked: 7), 1 ... 7)
        XCTAssertEqual(UnlockRules.difficulties(pro: true, unlocked: 0), 1 ... 1)
        XCTAssertEqual(UnlockRules.difficulties(pro: true, unlocked: 14), 1 ... 10)
    }

    func testUnlockCardOnlyForFreePaywallOutcome() {
        XCTAssertTrue(UnlockRules.showsUnlockCard(outcome: .paywall, pro: false))
        XCTAssertFalse(UnlockRules.showsUnlockCard(outcome: .paywall, pro: true))
        XCTAssertFalse(UnlockRules.showsUnlockCard(outcome: .evicted, pro: false))
        XCTAssertFalse(UnlockRules.showsUnlockCard(outcome: .abandoned, pro: false))
        XCTAssertFalse(UnlockRules.showsUnlockCard(outcome: nil, pro: false))
    }

    func testUnlockCardShowsRentOfActTwo() {
        let rent = UnlockRules.nextActRent(difficulty: 1, curios: [], catalog: catalog)
        XCTAssertEqual(rent, Economy.rent(act: 2, difficulty: 1, curios: [], catalog: catalog))
        XCTAssertEqual(rent, catalog.balance.rentBase[1])
    }

    func testFreeItemsCollectible() {
        let proOnly = catalog.items.first { !$0.free }
        let free = catalog.items.first { $0.free }
        if let proOnly { XCTAssertFalse(UnlockRules.itemCollectible(proOnly, pro: false)) }
        if let free { XCTAssertTrue(UnlockRules.itemCollectible(free, pro: false)) }
    }

    // MARK: Startschalter

    func testLaunchSwitches() {
        let plain = LaunchSwitches(arguments: [], environment: [:])
        XCTAssertFalse(plain.automated)
        XCTAssertNil(plain.scene)
        let scene = LaunchSwitches(arguments: ["-krempelScene", "chain"], environment: [:])
        XCTAssertNil(scene.scene, "Vorbereitete Spielstände nur in der Automation")
        XCTAssertFalse(LaunchSwitches(arguments: ["-krempelProPreview"], environment: [:]).proPreview)
        let ui = LaunchSwitches(arguments: ["-krempelUITest", "-krempelSeed", "42", "-krempelScene", "book",
                                            "-krempelProPreview"], environment: [:])
        XCTAssertTrue(ui.automated)
        XCTAssertEqual(ui.seed, 42)
        XCTAssertEqual(ui.scene, "book")
        XCTAssertTrue(ui.proPreview)
    }

    func testOddsAlwaysSumToHundred() {
        XCTAssertEqual(OddsMath.percents([40, 30, 30]), [40, 30, 30])
        XCTAssertEqual(OddsMath.percents([1, 1, 1]).reduce(0, +), 100)
        XCTAssertEqual(OddsMath.percents([0, 5]), [0, 100])
        for crate in catalog.crates {
            XCTAssertEqual(OddsMath.percents(crate.tagOdds.map(\.weight)).reduce(0, +), 100, crate.id)
            XCTAssertEqual(OddsMath.percents(crate.rarityOdds.map(\.weight)).reduce(0, +), 100, crate.id)
        }
    }

    // MARK: Kauf (Automation)

    func testAutomationShopShowsStorePriceButCannotBuy() async {
        let shop = ProShop(switches: LaunchSwitches(arguments: ["-krempelUITest"], environment: [:]))
        await shop.stockShelf()
        XCTAssertNotNil(shop.displayPrice)
        XCTAssertFalse(shop.canPurchase, "In der Automation wird nie gekauft")
        await shop.recount()
        XCTAssertFalse(shop.proInHand)
        XCTAssertTrue(shop.checked)
        let preview = ProShop(switches: LaunchSwitches(arguments: ["-krempelUITest", "-krempelProPreview"], environment: [:]))
        await preview.recount()
        XCTAssertTrue(preview.proInHand)
    }

    // MARK: Spielablauf der App

    func testFreeRunIsDeterministicAndAutosaves() {
        let a = automatedSession()
        a.startRun(merchant: "hilde", difficulty: 1, daily: false)
        let b = automatedSession()
        b.startRun(merchant: "hilde", difficulty: 1, daily: false)
        XCTAssertEqual(a.run?.offers, b.run?.offers, "Fester Seed → gleiche Kisten")
        XCTAssertEqual(a.run?.pro, false)
        XCTAssertEqual(a.route, .run)
        XCTAssertTrue(a.hasActiveRun)
    }

    func testFreeRunCannotUseProMerchantViaDaily() {
        let s = automatedSession()
        s.startRun(merchant: "kalle", difficulty: 5, daily: true)
        XCTAssertEqual(s.run?.merchantId, "hilde")
        XCTAssertEqual(s.run?.difficulty, 1)
        XCTAssertEqual(s.run?.upgrades, [])
    }

    func testBuyingCrateStampsAndOpensUnpack() {
        let s = automatedSession()
        s.startRun(merchant: "hilde", difficulty: 1, daily: false)
        guard let run = s.run, let index = run.offers.firstIndex(where: { $0.price <= run.cash }) else {
            return XCTFail("Keine bezahlbare Kiste")
        }
        let before = s.meta.stamps.count
        s.buyCrate(at: index)
        XCTAssertNotNil(s.unpacking)
        XCTAssertFalse(s.unpacking?.isEmpty ?? true)
        XCTAssertGreaterThan(s.meta.stamps.count, before, "Stempel sofort im Sammelbuch")
        XCTAssertEqual(s.run?.offers[index].bought, true)
    }

    func testWholeDayThroughSession() {
        let s = automatedSession()
        s.startRun(merchant: "hilde", difficulty: 1, daily: false)
        if let run = s.run, let index = run.offers.firstIndex(where: { $0.price <= run.cash }) {
            s.buyCrate(at: index)
        }
        s.finishShopping()
        XCTAssertEqual(s.run?.phase, .arranging)
        s.autoArrange()
        XCTAssertFalse(s.previewScores.isEmpty)
        s.openMarket()
        XCTAssertEqual(s.run?.phase, .market)
        var guardCount = 0
        while s.currentQuote != nil, guardCount < 40 {
            s.respond(.accept)
            guardCount += 1
        }
        s.closeMarket()
        XCTAssertEqual(s.run?.phase, .evening)
        s.endDay()
        XCTAssertEqual(s.run?.day, 2)
        XCTAssertEqual(s.run?.phase, .shopping)
    }

    func testProPurchaseResumesPaywallRun() throws {
        let s = automatedSession(extra: ["-krempelScene", "unlock"])
        guard let run = s.run else {
            throw XCTSkip("Kein Seed mit bezahlter Akt-1-Miete gefunden")
        }
        XCTAssertEqual(run.outcome, .paywall)
        XCTAssertTrue(UnlockRules.showsUnlockCard(outcome: run.outcome, pro: s.isPro))
        s.setPro(true)
        XCTAssertEqual(s.run?.act, 2, "Nach dem Kauf geht derselbe Lauf in Akt 2 weiter")
        XCTAssertEqual(s.run?.phase, .shopping)
        XCTAssertNil(s.run?.outcome)
    }

    func testAbandonRecordsMeta() {
        let s = automatedSession()
        s.startRun(merchant: "hilde", difficulty: 1, daily: false)
        let runs = s.meta.runs
        s.abandonRun()
        XCTAssertEqual(s.run?.phase, .ended)
        XCTAssertEqual(s.meta.runs, runs + 1, "Fortschritt wird immer gutgeschrieben")
        s.abandonRun()
        XCTAssertEqual(s.meta.runs, runs + 1, "Nur einmal verbucht")
        XCTAssertFalse(s.hasActiveRun)
        s.restart()
        XCTAssertTrue(s.hasActiveRun, "Sofort-Neustart")
    }
}
