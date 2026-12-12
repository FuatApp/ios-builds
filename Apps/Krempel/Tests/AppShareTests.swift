import XCTest
import KrempelCore
@testable import Krempel

/// 1.1 Ergebniskarte und Herausforderung per Link: Link hin und zurück, Abwehr kaputter Links, gleicher Markt
/// für Gratis und Pro, „Schatz des Tages“, Karte druckt in 1080 × 1350.
@MainActor
final class AppShareTests: XCTestCase {
    private let catalog = Catalog.shared

    private func automatedSession(extra: [String] = []) -> GameSession {
        let switches = LaunchSwitches(arguments: ["-krempelUITest", "-krempelSeed", "7"] + extra, environment: [:])
        let prefs = KrempelPrefs(store: UserDefaults(suiteName: "krempel.tests.share.\(UUID().uuidString)") ?? .standard)
        return GameSession(catalog: catalog, switches: switches, feedback: Feedback(prefs: prefs, silent: true))
    }

    private func playedRun(seed: UInt64, pro: Bool, freePool: Bool = false, days: Int = 2) -> RunState {
        var r = RunState.new(merchant: "hilde", difficulty: 1, seed: seed, daily: false, pro: pro, upgrades: [],
                             catalog: catalog, freePool: freePool)
        for _ in 0 ..< days where r.phase != .ended {
            AutoPlayer.greedyDay(&r, catalog: catalog)
        }
        if r.phase != .ended { r.abandon() }
        return r
    }

    // MARK: Link

    func testLinkRoundTripBothForms() {
        let link = ChallengeLink(seed: 123_456_789, merchant: "hilde", difficulty: 3, freePool: false,
                                 upgrades: ["awning"], target: 4_321)
        XCTAssertEqual(link.appURL.scheme, "krempel")
        XCTAssertEqual(ChallengeLink(url: link.appURL), link)
        XCTAssertEqual(link.webURL.host, "fuatapp.github.io")
        XCTAssertEqual(ChallengeLink(url: link.webURL), link)
        XCTAssertTrue(link.code.hasPrefix("K-"))
    }

    func testBrokenOrForeignLinksAreIgnored() {
        let bad = [
            "krempel://challenge?v=2&s=5&m=hilde&d=1&f=1&t=10",          // unbekannte Version
            "krempel://challenge?v=1&s=0&m=hilde&d=1&f=1&t=10",          // Seed 0
            "krempel://challenge?v=1&s=5&m=Hilde!&d=1&f=1&t=10",         // Kennung mit Sonderzeichen
            "krempel://challenge?v=1&s=5&m=hilde&d=11&f=1&t=10",         // Stufe zu hoch
            "krempel://challenge?v=1&s=5&m=hilde&d=1&f=2&t=10",          // Bestand unklar
            "krempel://challenge?v=1&s=5&m=hilde&d=1&f=1&t=123456789",   // Ziel zu lang
            "krempel://other?v=1&s=5&m=hilde&d=1&f=1&t=10",              // falscher Host
            "https://example.com/krempel/c.html?v=1&s=5&m=hilde&d=1&f=1&t=10"
        ]
        for text in bad {
            XCTAssertNil(ChallengeLink(url: URL(string: text)!), text)
        }
    }

    func testSanitizeDropsUnknownMerchantAndUpgrades() {
        let ghost = ChallengeLink(seed: 5, merchant: "nobody", difficulty: 1, freePool: true, upgrades: [], target: 1)
        XCTAssertNil(ChallengeRules.sanitized(ghost, catalog: catalog))
        let messy = ChallengeLink(seed: 5, merchant: "hilde", difficulty: 1, freePool: true,
                                  upgrades: ["awning", "awning", "x.unknown"], target: 1)
        XCTAssertEqual(ChallengeRules.sanitized(messy, catalog: catalog)?.upgrades, ["awning"])
    }

    func testFreeChallengeIsPlayableWithoutPro() {
        let free = ChallengeLink(seed: 5, merchant: "hilde", difficulty: 1, freePool: true, upgrades: [], target: 1)
        XCTAssertTrue(ChallengeRules.playable(free, pro: false, catalog: catalog))
        let proStock = ChallengeLink(seed: 5, merchant: "hilde", difficulty: 1, freePool: false, upgrades: [], target: 1)
        XCTAssertFalse(ChallengeRules.playable(proStock, pro: false, catalog: catalog))
        XCTAssertTrue(ChallengeRules.playable(proStock, pro: true, catalog: catalog))
        let hard = ChallengeLink(seed: 5, merchant: "hilde", difficulty: 4, freePool: true, upgrades: [], target: 1)
        XCTAssertFalse(ChallengeRules.playable(hard, pro: false, catalog: catalog))
        XCTAssertFalse(ChallengeRules.beaten(earned: 10, target: 10))
        XCTAssertTrue(ChallengeRules.beaten(earned: 11, target: 10))
    }

    // MARK: Gleicher Markt

    /// Gratis-Herausforderung im Pro-Lauf: gleicher Seed → dieselben Stücke, derselbe Erlös wie beim Absender.
    func testFreePoolMakesProRunIdenticalToFreeRun() {
        for seed in UInt64(1) ... 5 {
            let free = playedRun(seed: seed, pro: false, days: 1)
            let proFree = playedRun(seed: seed, pro: true, freePool: true, days: 1)
            XCTAssertEqual(free.earned, proFree.earned, "Seed \(seed)")
            XCTAssertEqual(free.bestSale, proFree.bestSale, "Seed \(seed)")
            XCTAssertFalse(proFree.drawsFromFullPool)
            XCTAssertTrue(ChallengeLink(run: free).freePool)
        }
    }

    /// Gratis-Absender endet nach Akt 1; ein Pro-Spieler auf demselben Markt endet dort auch (fairer Vergleich).
    func testFreeChallengeEndsAfterActOneEvenForPro() {
        var checked = 0
        for seed in UInt64(1) ... 40 {
            let free = playedRun(seed: seed, pro: false, days: 8)
            guard free.outcome == .paywall else { continue }
            let proFree = playedRun(seed: seed, pro: true, freePool: true, days: 8)
            XCTAssertEqual(proFree.outcome, .paywall, "Seed \(seed)")
            XCTAssertEqual(proFree.earned, free.earned, "Seed \(seed)")
            checked += 1
        }
        XCTAssertGreaterThan(checked, 0, "Kein Seed mit bezahlter Akt-1-Miete")
    }

    func testOldSaveWithoutNewKeysStillLoads() throws {
        let run = playedRun(seed: 9, pro: false, days: 1)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(run)) as! [String: Any]
        json.removeValue(forKey: "bestSale")
        json.removeValue(forKey: "freePool")
        let old = try JSONDecoder().decode(RunState.self,
                                          from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(old.bestSale)
        XCTAssertNil(old.freePool)
        XCTAssertEqual(old.earned, run.earned)
    }

    // MARK: Karte

    func testBestSaleIsTheMostValuableSale() {
        var found = false
        for seed in UInt64(1) ... 10 {
            let run = playedRun(seed: seed, pro: true)
            guard let best = run.bestSale else { continue }
            found = true
            XCTAssertGreaterThan(best.revenue, 0)
            XCTAssertLessThanOrEqual(best.revenue, run.earned)
            XCTAssertNotNil(catalog.items.first { $0.id == best.itemId })
        }
        XCTAssertTrue(found, "In 10 Läufen wurde nichts verkauft")
    }

    func testCardFactsAndChallengeOutcome() {
        let run = playedRun(seed: 7, pro: false)
        let facts = CardFacts.make(run: run, catalog: catalog, lang: .en, challenge: nil)
        XCTAssertEqual(facts.earned, run.earned)
        XCTAssertEqual(facts.code, ChallengeLink.code(seed: run.seed))
        XCTAssertEqual(ChallengeLink(url: facts.link), ChallengeLink(run: run))
        XCTAssertTrue(facts.message.contains(facts.link.absoluteString))
        XCTAssertFalse(facts.headline.isEmpty)
        XCTAssertFalse(facts.summary.isEmpty)
        if run.bestSale != nil { XCTAssertNotNil(facts.best) }

        let lower = ChallengeLink(seed: run.seed, merchant: "hilde", difficulty: 1, freePool: true, upgrades: [],
                                  target: max(run.earned - 1, 0))
        let higher = ChallengeLink(seed: run.seed, merchant: "hilde", difficulty: 1, freePool: true, upgrades: [],
                                   target: run.earned + 1)
        let other = ChallengeLink(seed: run.seed &+ 1, merchant: "hilde", difficulty: 1, freePool: true, upgrades: [],
                                  target: 0)
        let won = CardFacts.make(run: run, catalog: catalog, lang: .en, challenge: lower)
        let lost = CardFacts.make(run: run, catalog: catalog, lang: .en, challenge: higher)
        let unrelated = CardFacts.make(run: run, catalog: catalog, lang: .en, challenge: other)
        if run.earned > 0 { XCTAssertNotEqual(won.headline, lost.headline) }
        XCTAssertEqual(unrelated.headline, facts.headline, "Fremde Herausforderung darf die Karte nicht ändern")
    }

    func testCardPressesAt1080x1350() throws {
        let run = playedRun(seed: 7, pro: true)
        let facts = CardFacts.make(run: run, catalog: catalog, lang: .de, challenge: nil)
        let image = try XCTUnwrap(CardPress.press(facts))
        XCTAssertEqual(image.size.width * image.scale, 1080, accuracy: 1)
        XCTAssertEqual(image.size.height * image.scale, 1350, accuracy: 1)
        XCTAssertNotNil(image.pngData())
    }

    // MARK: Ablauf in der App

    func testReceiveAndAcceptStartsTheSameMarket() {
        let session = automatedSession()
        let link = ChallengeLink(seed: 4242, merchant: "hilde", difficulty: 1, freePool: true, upgrades: [], target: 99)
        XCTAssertTrue(session.receive(link.webURL))
        XCTAssertEqual(session.invitation, link)
        XCTAssertTrue(session.invitationPlayable)
        session.acceptInvitation()
        XCTAssertNil(session.invitation)
        XCTAssertEqual(session.run?.seed, 4242)
        XCTAssertEqual(session.run?.freePool, true)
        XCTAssertEqual(session.activeChallenge, link)
        XCTAssertEqual(session.route, .run)

        XCTAssertFalse(session.receive(URL(string: "https://example.com")!))
        XCTAssertNil(session.invitation)
    }

    func testEndedSceneOffersCard() {
        let session = automatedSession(extra: ["-krempelScene", "ended"])
        XCTAssertEqual(session.run?.phase, .ended)
        let facts = session.cardFacts()
        XCTAssertNotNil(facts)
        XCTAssertEqual(facts?.earned, session.run?.earned)
    }
}
