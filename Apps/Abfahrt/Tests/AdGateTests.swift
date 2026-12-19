import XCTest
@testable import Abfahrt

final class AdGateDecisionTests: XCTestCase {

    private let id = "123456789"

    func testProNeverRunsEvenWithConsentAndID() {
        for region in [AdRegion.consentRequired, .noConsentRequired] {
            for consent in [AdConsent?.none, .personalized, .nonPersonalized] {
                XCTAssertEqual(AdGate.decide(isPro: true, isAutomation: false, appID: id,
                                             region: region, consent: consent), .off(.pro))
            }
        }
    }

    func testAutomationNeverRuns() {
        XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: true, appID: id,
                                     region: .noConsentRequired, consent: .personalized), .off(.automation))
    }

    func testProWinsOverAutomation() {
        XCTAssertEqual(AdGate.decide(isPro: true, isAutomation: true, appID: id,
                                     region: .noConsentRequired, consent: nil), .off(.pro))
    }

    func testMissingOrEmptyAppIDMeansOff() {
        for raw in [nil, "", "   ", "\n", "$(STARTIO_APP_ID)"] as [String?] {
            XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: false, appID: raw,
                                         region: .noConsentRequired, consent: .personalized), .off(.noAppID),
                           "appID \(String(describing: raw))")
        }
    }

    func testNormalizedAppID() {
        XCTAssertNil(AdGate.normalizedAppID(nil))
        XCTAssertNil(AdGate.normalizedAppID(42))
        XCTAssertNil(AdGate.normalizedAppID(""))
        XCTAssertEqual(AdGate.normalizedAppID("  204835 "), "204835")
    }

    func testConsentRegionWithoutAnswerAsksFirst() {
        XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: false, appID: id,
                                     region: .consentRequired, consent: nil), .askConsent)
        XCTAssertFalse(AdDecision.askConsent.allowsSDK)
    }

    func testConsentYesIsPersonalizedNoIsNot() {
        XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: false, appID: id,
                                     region: .consentRequired, consent: .personalized), .run(personalized: true))
        XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: false, appID: id,
                                     region: .consentRequired, consent: .nonPersonalized), .run(personalized: false))
    }

    func testOutsideConsentRegionRunsPersonalizedUntilSwitchedOff() {
        XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: false, appID: id,
                                     region: .noConsentRequired, consent: nil), .run(personalized: true))
        XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: false, appID: id,
                                     region: .noConsentRequired, consent: .nonPersonalized), .run(personalized: false))
    }
}

final class AdProviderSelectionTests: XCTestCase {

    private let both: Set<AdProviderKind> = [.levelplay, .startio]

    private func resolve(_ provider: Any?,
                         startio: Any? = "159063316",
                         key: Any? = "295cc8ac5",
                         banner: Any? = "fpnc5l6muhazvb7f",
                         inter: Any? = "qeecwsll5j5yhqgx",
                         compiled: Set<AdProviderKind>? = nil) -> AdConfig? {
        AdGate.resolveConfig(provider: provider, startioAppID: startio, levelPlayAppKey: key,
                             levelPlayBannerUnit: banner, levelPlayInterstitialUnit: inter,
                             compiled: compiled ?? both)
    }

    func testLevelPlaySelectedWithAllIDs() {
        XCTAssertEqual(resolve("levelplay"),
                       AdConfig(provider: .levelplay, appKey: "295cc8ac5",
                                bannerUnit: "fpnc5l6muhazvb7f", interstitialUnit: "qeecwsll5j5yhqgx"))
        XCTAssertEqual(resolve(" LevelPlay ")?.provider, .levelplay)
    }

    func testStartioSelectedWithAppID() {
        XCTAssertEqual(resolve("startio"),
                       AdConfig(provider: .startio, appKey: "159063316", bannerUnit: nil, interstitialUnit: nil))
        XCTAssertEqual(resolve("startio")?.hasBanner, true)
        XCTAssertEqual(resolve("startio")?.hasInterstitial, true)
    }

    func testNoneMissingOrUnknownProviderMeansOff() {
        for raw in [nil, "", "  ", "none", "NONE", "applovin", "admob", "$(AD_PROVIDER)", 1] as [Any?] {
            XCTAssertNil(resolve(raw), "provider \(String(describing: raw))")
        }
    }

    func testMissingIDsMeanOff() {
        XCTAssertNil(resolve("levelplay", key: nil))
        XCTAssertNil(resolve("levelplay", key: ""))
        XCTAssertNil(resolve("levelplay", banner: "", inter: nil), "LevelPlay ohne jede Ad-Unit")
        XCTAssertNil(resolve("startio", startio: ""), "Start.io ohne App-ID (Abfahrt-Standard)")
        XCTAssertNil(resolve("startio", startio: nil))
    }

    func testSingleLevelPlayFormatStaysOptional() {
        let bannerOnly = resolve("levelplay", inter: "")
        XCTAssertEqual(bannerOnly?.hasBanner, true)
        XCTAssertEqual(bannerOnly?.hasInterstitial, false)
        let interOnly = resolve("levelplay", banner: nil)
        XCTAssertEqual(interOnly?.hasBanner, false)
        XCTAssertEqual(interOnly?.hasInterstitial, true)
    }

    func testProviderNotInBuildMeansOff() {
        XCTAssertNil(resolve("startio", compiled: [.levelplay]), "Start.io-Fetch gescheitert")
        XCTAssertNil(resolve("levelplay", compiled: [.startio]))
        XCTAssertNil(resolve("levelplay", compiled: []))
    }

    func testOtherProvidersIDsDoNotLeakIn() {
        // Start.io gewählt: LevelPlay-IDs werden ignoriert und umgekehrt.
        XCTAssertNil(resolve("startio", startio: "", key: "295cc8ac5"))
        XCTAssertNil(resolve("levelplay", startio: "159063316", key: nil))
    }

    func testProNeverRunsForAnyProvider() {
        for config in [resolve("levelplay"), resolve("startio")] {
            XCTAssertNotNil(config)
            XCTAssertEqual(AdGate.decide(isPro: true, isAutomation: false, config: config,
                                         region: .noConsentRequired, consent: .personalized), .off(.pro))
        }
    }

    func testNoConfigMeansOffAndConfigFollowsConsentRules() {
        XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: false, config: nil,
                                     region: .noConsentRequired, consent: .personalized), .off(.noAppID))
        XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: false, config: resolve("levelplay"),
                                     region: .consentRequired, consent: nil), .askConsent)
        XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: false, config: resolve("levelplay"),
                                     region: .consentRequired, consent: .nonPersonalized), .run(personalized: false))
    }

    func testPartnerNames() {
        XCTAssertEqual(AdProviderKind.levelplay.partnerName, "Unity LevelPlay")
        XCTAssertEqual(AdProviderKind.startio.partnerName, "Start.io")
    }
}

final class AdRegionTests: XCTestCase {

    func testEEAUKSwitzerlandNeedConsent() {
        for code in ["DEU", "FRA", "NOR", "ISL", "LIE", "GBR", "CHE", "AUT"] {
            XCTAssertEqual(AdRegion.classify(storefrontAlpha3: code, localeAlpha2: nil), .consentRequired, code)
        }
        for code in ["DE", "fr", "NO", "GB", "CH", "IE"] {
            XCTAssertEqual(AdRegion.classify(storefrontAlpha3: nil, localeAlpha2: code), .consentRequired, code)
        }
    }

    func testOutsideNeedsNoConsent() {
        XCTAssertEqual(AdRegion.classify(storefrontAlpha3: "USA", localeAlpha2: "US"), .noConsentRequired)
        XCTAssertEqual(AdRegion.classify(storefrontAlpha3: "JPN", localeAlpha2: nil), .noConsentRequired)
        XCTAssertEqual(AdRegion.classify(storefrontAlpha3: nil, localeAlpha2: "TR"), .noConsentRequired)
    }

    func testUnknownRegionNeedsConsent() {
        XCTAssertEqual(AdRegion.classify(storefrontAlpha3: nil, localeAlpha2: nil), .consentRequired)
        XCTAssertEqual(AdRegion.classify(storefrontAlpha3: "", localeAlpha2: "  "), .consentRequired)
        XCTAssertEqual(AdRegion.classify(storefrontAlpha3: "ZZZ", localeAlpha2: "ZZ"), .consentRequired)
        XCTAssertEqual(AdRegion.classify(storefrontAlpha3: nil, localeAlpha2: "001"), .consentRequired)
    }

    func testEitherSourceInConsentRegionWins() {
        // US-Storefront, aber Gerät auf Deutschland gestellt (oder umgekehrt) → lieber fragen.
        XCTAssertEqual(AdRegion.classify(storefrontAlpha3: "USA", localeAlpha2: "DE"), .consentRequired)
        XCTAssertEqual(AdRegion.classify(storefrontAlpha3: "DEU", localeAlpha2: "US"), .consentRequired)
    }
}

final class AdPlacementTests: XCTestCase {

    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private let running = AdDecision.run(personalized: true)

    private func may(_ placement: AdPlacement = .afterParkingSaved,
                     decision: AdDecision? = nil,
                     sdkReady: Bool = true,
                     adLoaded: Bool = true,
                     blockingUI: Bool = false,
                     lastShown: Date? = nil,
                     after seconds: TimeInterval = 0) -> Bool {
        AdGate.mayShowInterstitial(placement, decision: decision ?? running, sdkReady: sdkReady,
                                   adLoaded: adLoaded, blockingUI: blockingUI,
                                   lastShown: lastShown, now: t0.addingTimeInterval(seconds))
    }

    func testOnlyAllowedMomentsShowInterstitial() {
        XCTAssertTrue(may(.afterParkingSaved))
        XCTAssertTrue(may(.afterTripEnded))
        XCTAssertFalse(may(.tripsBanner))
    }

    func testNeverWhenOffOrAskingOrNotReady() {
        XCTAssertFalse(may(decision: .off(.pro)))
        XCTAssertFalse(may(decision: .off(.automation)))
        XCTAssertFalse(may(decision: .off(.noAppID)))
        XCTAssertFalse(may(decision: .askConsent))
        XCTAssertFalse(may(sdkReady: false))
        XCTAssertFalse(may(adLoaded: false))
    }

    func testNeverOverPaywallPurchaseOrSetup() {
        XCTAssertFalse(may(blockingUI: true))
    }

    func testNonPersonalizedStillAllowed() {
        XCTAssertTrue(may(decision: .run(personalized: false)))
    }

    func testCooldownThreeMinutes() {
        XCTAssertEqual(AdGate.interstitialCooldown, 180)
        XCTAssertFalse(may(lastShown: t0, after: 60))
        XCTAssertFalse(may(lastShown: t0, after: 179.9))
        XCTAssertTrue(may(lastShown: t0, after: 180))
        XCTAssertTrue(may(lastShown: t0, after: 3600))
    }

    func testClockMovedBackDoesNotAllowBurst() {
        XCTAssertFalse(may(lastShown: t0, after: -30))
    }

    func testBannerOnlyInTripsAndOnlyWhenRunning() {
        XCTAssertTrue(AdGate.mayShowBanner(.tripsBanner, decision: running, sdkReady: true))
        XCTAssertFalse(AdGate.mayShowBanner(.tripsBanner, decision: running, sdkReady: false))
        XCTAssertFalse(AdGate.mayShowBanner(.tripsBanner, decision: .off(.pro), sdkReady: true))
        XCTAssertFalse(AdGate.mayShowBanner(.tripsBanner, decision: .askConsent, sdkReady: true))
        XCTAssertFalse(AdGate.mayShowBanner(.afterParkingSaved, decision: running, sdkReady: true))
    }

    func testNeverWhileWaitingForTracking() {
        XCTAssertFalse(may(decision: .awaitingTracking))
        XCTAssertFalse(AdDecision.awaitingTracking.allowsSDK)
        XCTAssertFalse(AdGate.mayShowBanner(.tripsBanner, decision: .awaitingTracking, sdkReady: true))
    }
}

/// Der App-Host im Unit-Test darf das SDK nie starten.
@MainActor
final class AdsManagerHostTests: XCTestCase {
    func testTestHostIsTreatedAsAutomation() async {
        XCTAssertTrue(AdsManager.isAutomation)
        let suite = "ads.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let ads = AdsManager(defaults: defaults)
        await ads.update(isPro: false)
        XCTAssertFalse(ads.decision.allowsSDK)
        XCTAssertFalse(ads.sdkReady)
        XCTAssertFalse(ads.mayShowBanner(.tripsBanner))
    }

    /// Ausgelieferte Info.plist: LevelPlay ist Standard, das SDK steckt im Build (SPM),
    /// trotzdem startet im Test-Host nichts.
    func testShippedConfigIsLevelPlayButStaysOffInTests() async {
        XCTAssertTrue(AdsManager.compiledProviders.contains(.levelplay))
        let suite = "ads.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let ads = AdsManager(defaults: defaults)
        XCTAssertEqual(ads.config?.provider, .levelplay)
        XCTAssertEqual(ads.config?.appKey, "295cc8ac5")
        XCTAssertEqual(ads.partnerName, "Unity LevelPlay")
        await ads.update(isPro: false)
        XCTAssertFalse(ads.decision.allowsSDK)
        XCTAssertFalse(ads.sdkReady)
    }
}
