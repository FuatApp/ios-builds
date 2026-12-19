import XCTest
@testable import Abfahrt

/// Monetarisierung: Abo Monat/Jahr + Lifetime, kein Probeabo, Paywall einmal nach dem Aha-Moment.
final class StoreTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: Produkte

    func testProductIDs() {
        XCTAssertEqual(ProPlan.monthly.productID, "de.appsjedewoche.abfahrt.pro.monthly")
        XCTAssertEqual(ProPlan.yearly.productID, "de.appsjedewoche.abfahrt.pro.yearly")
        // Lifetime behält die alte Einmalkauf-ID (bestehende Käufe bleiben gültig).
        XCTAssertEqual(ProPlan.lifetime.productID, "de.appsjedewoche.abfahrt.pro")
        XCTAssertEqual(Set(ProStore.allProductIDs).count, 3)
        for plan in ProPlan.allCases { XCTAssertEqual(ProPlan(productID: plan.productID), plan) }
        XCTAssertNil(ProPlan(productID: "de.appsjedewoche.andere.pro"))
        XCTAssertTrue(ProPlan.monthly.isSubscription)
        XCTAssertTrue(ProPlan.yearly.isSubscription)
        XCTAssertFalse(ProPlan.lifetime.isSubscription)
    }

    func testLifetimeShownNextToYearly() {
        XCTAssertEqual(Array(ProPlan.allCases.prefix(2)), [.yearly, .lifetime])
    }

    // MARK: Berechtigung

    func testLifetimeGrantsUntilRevoked() {
        let id = ProPlan.lifetime.productID
        XCTAssertTrue(ProStore.grantsPro(productID: id, revocationDate: nil, expirationDate: nil, now: now))
        XCTAssertFalse(ProStore.grantsPro(productID: id, revocationDate: now, expirationDate: nil, now: now))
    }

    func testSubscriptionGrantsOnlyWhileActive() {
        let id = ProPlan.yearly.productID
        XCTAssertTrue(ProStore.grantsPro(productID: id, revocationDate: nil,
                                         expirationDate: now.addingTimeInterval(60), now: now))
        XCTAssertFalse(ProStore.grantsPro(productID: id, revocationDate: nil,
                                          expirationDate: now.addingTimeInterval(-60), now: now))
        XCTAssertFalse(ProStore.grantsPro(productID: id, revocationDate: now,
                                          expirationDate: now.addingTimeInterval(60), now: now))
    }

    func testUnknownProductNeverGrants() {
        XCTAssertFalse(ProStore.grantsPro(productID: "x", revocationDate: nil, expirationDate: nil, now: now))
    }

    func testStrongestPlanPrefersLifetime() {
        XCTAssertEqual(ProStore.strongestPlan([.monthly, .lifetime, .yearly]), .lifetime)
        XCTAssertEqual(ProStore.strongestPlan([.monthly, .yearly]), .yearly)
        XCTAssertNil(ProStore.strongestPlan([]))
    }

    // MARK: Preisrechnung (Anzeige kommt aus StoreKit, hier nur die Arithmetik)

    func testYearlyMonthlyEquivalent() {
        XCTAssertEqual(ProStore.monthlyEquivalent(of: 36), 3)
        let eq = NSDecimalNumber(decimal: ProStore.monthlyEquivalent(of: Decimal(string: "34.99")!)).doubleValue
        XCTAssertEqual(eq, 2.9158, accuracy: 0.001)
    }

    func testSavingsPercent() {
        XCTAssertEqual(ProStore.savingsPercent(yearly: Decimal(string: "34.99")!, monthly: Decimal(string: "5.99")!), 51)
        XCTAssertNil(ProStore.savingsPercent(yearly: 120, monthly: 10))
        XCTAssertNil(ProStore.savingsPercent(yearly: 130, monthly: 10))
        XCTAssertNil(ProStore.savingsPercent(yearly: 10, monthly: 0))
    }

    // MARK: Paywall nach dem Aha-Moment

    private func freshDefaults() -> UserDefaults {
        let suite = "abfahrt.tests.paywall.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        d.removePersistentDomain(forName: suite)
        return d
    }

    func testPaywallTriggerFiresOnce() {
        let trigger = PaywallTrigger(defaults: freshDefaults())
        XCTAssertTrue(trigger.consume(isPro: false))
        XCTAssertFalse(trigger.consume(isPro: false))
        XCTAssertTrue(trigger.alreadyShown)
        trigger.reset()
        XCTAssertTrue(trigger.consume(isPro: false))
    }

    func testPaywallTriggerNeverForPro() {
        let trigger = PaywallTrigger(defaults: freshDefaults())
        XCTAssertFalse(trigger.consume(isPro: true))
        XCTAssertFalse(trigger.alreadyShown, "Pro darf den einmaligen Auftritt nicht verbrauchen")
    }

    // MARK: Repo-Dateien (Simulator liest den Quellbaum)

    private var appRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }

    private func readJSON(_ name: String) throws -> [String: Any] {
        let url = appRoot.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: url) else { throw XCTSkip("\(name) nicht lesbar") }
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testStoreKitConfigMatchesCode() throws {
        let json = try readJSON("Abfahrt.storekit")
        let products = try XCTUnwrap(json["products"] as? [[String: Any]])
        let lifetime = try XCTUnwrap(products.first { $0["productID"] as? String == ProPlan.lifetime.productID })
        XCTAssertEqual(lifetime["type"] as? String, "NonConsumable")
        XCTAssertEqual(lifetime["displayPrice"] as? String, "39.99")

        let groups = try XCTUnwrap(json["subscriptionGroups"] as? [[String: Any]])
        XCTAssertEqual(groups.count, 1, "Monat + Jahr gehören in EINE Gruppe")
        let subs = try XCTUnwrap(groups.first?["subscriptions"] as? [[String: Any]])
        var byID: [String: [String: Any]] = [:]
        for sub in subs { if let id = sub["productID"] as? String { byID[id] = sub } }
        let yearly = try XCTUnwrap(byID[ProPlan.yearly.productID])
        let monthly = try XCTUnwrap(byID[ProPlan.monthly.productID])
        XCTAssertEqual(yearly["recurringSubscriptionPeriod"] as? String, "P1Y")
        XCTAssertEqual(yearly["displayPrice"] as? String, "34.99")
        XCTAssertEqual(monthly["recurringSubscriptionPeriod"] as? String, "P1M")
        XCTAssertEqual(monthly["displayPrice"] as? String, "5.99")
        for sub in subs {
            // Kein Probeabo, kein Einführungsangebot.
            XCTAssertTrue(sub["introductoryOffer"] == nil || sub["introductoryOffer"] is NSNull,
                          "Einführungsangebot in \(sub["productID"] ?? "?")")
        }
    }

    private func strings(_ lang: String) throws -> [String: String] {
        let url = appRoot.appendingPathComponent("Resources/\(lang).lproj/Localizable.strings")
        guard let dict = NSDictionary(contentsOf: url) as? [String: String] else {
            throw XCTSkip("Localizable.strings (\(lang)) nicht lesbar")
        }
        return dict
    }

    func testNoTrialWordingAndKeysComplete() throws {
        let en = try strings("en")
        let de = try strings("de")
        let banned = ["trial", "probeabo", "probezeit", "testzeitraum", "gratis testen", "kostenlos testen"]
        for (lang, table) in [("en", en), ("de", de)] {
            for (key, value) in table {
                for word in banned {
                    XCTAssertFalse(value.lowercased().contains(word), "\(lang) \(key) enthält „\(word)\"")
                }
            }
        }
        let needed = ["paywall.benefit.adfree", "paywall.reload", "paywall.honest",
                      "paywall.terms.yearly", "paywall.terms.monthly", "paywall.terms.lifetime",
                      "paywall.period.yearly.perMonth", "paywall.plan.lifetime.badge",
                      "paywall.buy.yearly", "paywall.buy.monthly", "paywall.buy.lifetime",
                      "paywall.eula", "paywall.privacy", "paywall.restore"]
        for key in needed {
            XCTAssertNotNil(en[key], "EN fehlt \(key)")
            XCTAssertNotNil(de[key], "DE fehlt \(key)")
        }
        let paywallEN = Set(en.keys.filter { $0.hasPrefix("paywall.") })
        let paywallDE = Set(de.keys.filter { $0.hasPrefix("paywall.") })
        XCTAssertEqual(paywallEN, paywallDE)
        XCTAssertTrue(en["paywall.terms.yearly"]?.contains("renews automatically") == true)
        XCTAssertTrue(de["paywall.terms.yearly"]?.contains("verlängert sich automatisch") == true)
        XCTAssertTrue(en["paywall.benefit.adfree"]?.lowercased().contains("ad-free") == true)
        XCTAssertTrue(de["paywall.benefit.adfree"]?.lowercased().contains("werbefrei") == true)
    }
}
