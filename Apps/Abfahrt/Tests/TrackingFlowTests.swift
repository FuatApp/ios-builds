import XCTest
import UIKit
@testable import Abfahrt

// 1.1: iOS-Tracking-Abfrage beim ersten Start (App Review Dez. 2026, 2.1), Kaufstatus lokal,
// Bewertungsbitte im Erfolgsmoment.

final class TrackingRuleTests: XCTestCase {

    private let config = AdConfig(provider: .levelplay, appKey: "295cc8ac5",
                                  bannerUnit: "b", interstitialUnit: "i")

    func testAskOnlyForActiveFreeAppWithoutAnswer() {
        XCTAssertTrue(AdGate.shouldAskTracking(isPro: false, isAutomation: false, hasConfig: true,
                                               appActive: true, tracking: .open))
        XCTAssertFalse(AdGate.shouldAskTracking(isPro: true, isAutomation: false, hasConfig: true,
                                                appActive: true, tracking: .open), "Pro")
        XCTAssertFalse(AdGate.shouldAskTracking(isPro: false, isAutomation: true, hasConfig: true,
                                                appActive: true, tracking: .open), "UI-Test/Screenshot")
        XCTAssertFalse(AdGate.shouldAskTracking(isPro: false, isAutomation: false, hasConfig: false,
                                                appActive: true, tracking: .open), "Werbung aus")
        XCTAssertFalse(AdGate.shouldAskTracking(isPro: false, isAutomation: false, hasConfig: true,
                                                appActive: false, tracking: .open), "App nicht aktiv")
        XCTAssertFalse(AdGate.shouldAskTracking(isPro: false, isAutomation: false, hasConfig: true,
                                                appActive: true, tracking: .allowed))
        XCTAssertFalse(AdGate.shouldAskTracking(isPro: false, isAutomation: false, hasConfig: true,
                                                appActive: true, tracking: .refused))
    }

    func testNoAdsBeforeIOSAnswer() {
        for region in [AdRegion.consentRequired, .noConsentRequired] {
            for consent in [AdConsent?.none, .personalized, .nonPersonalized] {
                XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: false, config: config,
                                             region: region, consent: consent, tracking: .open),
                               .awaitingTracking)
            }
        }
    }

    func testRefusedMeansNonPersonalizedWithoutOwnQuestion() {
        XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: false, config: config,
                                     region: .consentRequired, consent: nil, tracking: .refused),
                       .run(personalized: false))
        XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: false, config: config,
                                     region: .noConsentRequired, consent: .personalized, tracking: .refused),
                       .run(personalized: false))
    }

    func testAllowedKeepsConsentRules() {
        XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: false, config: config,
                                     region: .consentRequired, consent: nil, tracking: .allowed), .askConsent)
        XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: false, config: config,
                                     region: .noConsentRequired, consent: nil, tracking: .allowed),
                       .run(personalized: true))
    }

    func testOffReasonsWinOverTracking() {
        XCTAssertEqual(AdGate.decide(isPro: true, isAutomation: false, config: config,
                                     region: .noConsentRequired, consent: nil, tracking: .open), .off(.pro))
        XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: true, config: config,
                                     region: .noConsentRequired, consent: nil, tracking: .open), .off(.automation))
        XCTAssertEqual(AdGate.decide(isPro: false, isAutomation: false, config: nil,
                                     region: .noConsentRequired, consent: nil, tracking: .allowed), .off(.noAppID))
    }
}

// MARK: - Ablauf im AdsManager mit Attrappen (kein echtes SDK, kein Systemdialog)

@MainActor
private final class FakeDoor {
    var status: IdfaReply = .open
    /// Was iOS nach dem Dialog meldet; `.open` = Dialog kam still nicht.
    var reply: IdfaReply = .allowed
    var active = true
    var asks = 0
    /// SDK-Starts, die zum Zeitpunkt eines Dialogs schon passiert waren.
    var startsAtAsk: [Int] = []
    weak var sdk: FakeSDK?

    var door: TrackingDoor {
        TrackingDoor(read: { [unowned self] in self.status },
                     ask: { [unowned self] in
                         self.asks += 1
                         self.startsAtAsk.append(self.sdk?.starts.count ?? 0)
                         self.status = self.reply
                     },
                     appActive: { [unowned self] in self.active })
    }
}

@MainActor
private final class FakeSDK: AdProvider {
    var starts: [Bool] = []
    var consentUpdates: [Bool] = []

    func start(personalized: Bool, consentTimestamp: Int, completion: @escaping @MainActor (Bool) -> Void) {
        starts.append(personalized)
        completion(true)
    }
    func updateConsent(personalized: Bool, consentTimestamp: Int) { consentUpdates.append(personalized) }
    var hasBanner: Bool { true }
    func makeBanner() -> UIView? { nil }
    func loadBanner(_ banner: UIView, presenter: UIViewController?) {}
    func destroyBanner(_ banner: UIView) {}
    func preloadInterstitial() {}
    func dropInterstitial() {}
    var interstitialReady: Bool { false }
    func showInterstitial(from presenter: UIViewController?) -> Bool { false }
}

@MainActor
final class TrackingFlowTests: XCTestCase {

    private var suites: [String] = []

    override func tearDown() {
        for suite in suites { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        suites = []
        super.tearDown()
    }

    private func manager(_ fake: FakeDoor, _ sdk: FakeSDK, region: AdRegion = .noConsentRequired,
                         automation: Bool = false) -> AdsManager {
        let suite = "abfahrt.tests.tracking.\(UUID().uuidString)"
        suites.append(suite)
        fake.sdk = sdk
        return AdsManager(defaults: UserDefaults(suiteName: suite)!, automation: automation,
                          door: fake.door, region: region, askDelay: 0,
                          providerFactory: { _ in sdk })
    }

    func testFirstStartAsksIOSBeforeSDKAndOnlyOnce() async {
        let fake = FakeDoor(), sdk = FakeSDK()
        let ads = manager(fake, sdk)
        XCTAssertNotNil(ads.config, "Ausgelieferte Info.plist muss Werbung konfigurieren")
        await ads.update(isPro: false)
        XCTAssertEqual(fake.asks, 1)
        XCTAssertEqual(fake.startsAtAsk, [0], "iOS-Dialog muss vor dem SDK-Start kommen")
        XCTAssertEqual(sdk.starts, [true])
        XCTAssertTrue(ads.sdkReady)
        await ads.update(isPro: false) // Rückkehr in den Vordergrund
        XCTAssertEqual(fake.asks, 1, "Kein zweiter Dialog, wenn iOS geantwortet hat")
        XCTAssertEqual(sdk.starts.count, 1)
    }

    func testSilentDialogStartsNothingAndAsksAgainNextTime() async {
        let fake = FakeDoor(), sdk = FakeSDK()
        fake.reply = .open
        let ads = manager(fake, sdk)
        await ads.update(isPro: false)
        XCTAssertEqual(fake.asks, 1)
        XCTAssertEqual(ads.decision, .awaitingTracking)
        XCTAssertTrue(sdk.starts.isEmpty, "Ohne iOS-Antwort kein SDK")
        fake.reply = .refused
        await ads.update(isPro: false)
        XCTAssertEqual(fake.asks, 2, "Nächster Vordergrund fragt erneut")
        XCTAssertEqual(sdk.starts, [false], "Abgelehnt → nur nicht personalisiert")
    }

    func testInactiveAppWaitsForForeground() async {
        let fake = FakeDoor(), sdk = FakeSDK()
        fake.active = false
        let ads = manager(fake, sdk)
        await ads.update(isPro: false)
        XCTAssertEqual(fake.asks, 0)
        XCTAssertTrue(sdk.starts.isEmpty)
        fake.active = true
        await ads.update(isPro: false)
        XCTAssertEqual(fake.asks, 1)
        XCTAssertEqual(sdk.starts.count, 1)
    }

    func testProAndAutomationNeverAsk() async {
        let proDoor = FakeDoor(), proSDK = FakeSDK()
        let pro = manager(proDoor, proSDK)
        await pro.update(isPro: true)
        XCTAssertEqual(proDoor.asks, 0)
        XCTAssertTrue(proSDK.starts.isEmpty)
        XCTAssertEqual(pro.decision, .off(.pro))

        let testDoor = FakeDoor(), testSDK = FakeSDK()
        let automated = manager(testDoor, testSDK, automation: true)
        await automated.update(isPro: false)
        XCTAssertEqual(testDoor.asks, 0)
        XCTAssertTrue(testSDK.starts.isEmpty)
        XCTAssertEqual(automated.decision, .off(.automation))
    }

    func testConsentRegionAsksOwnQuestionOnlyAfterIOSAllowed() async {
        let fake = FakeDoor(), sdk = FakeSDK()
        let ads = manager(fake, sdk, region: .consentRequired)
        await ads.update(isPro: false)
        XCTAssertEqual(fake.asks, 1)
        XCTAssertTrue(ads.needsConsentAnswer)
        XCTAssertTrue(sdk.starts.isEmpty)
        await ads.setConsent(.nonPersonalized)
        XCTAssertEqual(sdk.starts, [false])
    }

    func testConsentRegionRefusedSkipsOwnQuestion() async {
        let fake = FakeDoor(), sdk = FakeSDK()
        fake.reply = .refused
        let ads = manager(fake, sdk, region: .consentRequired)
        await ads.update(isPro: false)
        XCTAssertFalse(ads.needsConsentAnswer)
        XCTAssertEqual(sdk.starts, [false])
        XCTAssertFalse(ads.personalizedEnabled)
        XCTAssertTrue(ads.trackingRefused)
    }

    func testRevokedInIOSSettingsTurnsRunningSDKNonPersonalized() async {
        let fake = FakeDoor(), sdk = FakeSDK()
        let ads = manager(fake, sdk)
        await ads.update(isPro: false)
        XCTAssertEqual(sdk.starts, [true])
        fake.status = .refused
        await ads.update(isPro: false)
        XCTAssertEqual(sdk.consentUpdates, [false])
        XCTAssertEqual(fake.asks, 1)
    }
}

// MARK: - Kaufstatus lokal, Preise nebenher

@MainActor
final class LaunchOrderTests: XCTestCase {

    func testAdsDoNotWaitForPrices() async {
        var log: [String] = []
        await LaunchOrder.run(ownership: { log.append("owned"); return false },
                              ads: { isPro in log.append("ads:\(isPro)") },
                              prices: {
                                  log.append("prices-start")
                                  try? await Task.sleep(nanoseconds: 300_000_000)
                                  log.append("prices-done")
                              })
        XCTAssertEqual(log.first, "owned")
        let ads = try? XCTUnwrap(log.firstIndex(of: "ads:false"))
        let done = try? XCTUnwrap(log.firstIndex(of: "prices-done"))
        XCTAssertNotNil(ads)
        XCTAssertNotNil(done)
        if let ads, let done { XCTAssertLessThan(ads, done, "Werbung/ATT dürfen nicht auf Preise warten") }
    }

    func testOwnershipDecidesAds() async {
        var seen: Bool?
        await LaunchOrder.run(ownership: { true }, ads: { seen = $0 }, prices: {})
        XCTAssertEqual(seen, true)
    }
}

// MARK: - Bewertungsbitte

final class StudioReviewNudgeTests: XCTestCase {

    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func fresh() -> (StudioReviewNudge, String) {
        let suite = "abfahrt.tests.rating.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        d.removePersistentDomain(forName: suite)
        return (StudioReviewNudge(defaults: d), suite)
    }

    func testOnlyAfterFirstDesignedWidget() {
        let (invite, suite) = fresh()
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        XCTAssertFalse(invite.claim(now: t0, automation: false, blockingUI: false))
        invite.noteWidgetDesigned()
        XCTAssertTrue(invite.claim(now: t0, automation: false, blockingUI: false))
    }

    func testRareAtMostEvery120Days() {
        let (invite, suite) = fresh()
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        invite.noteWidgetDesigned()
        XCTAssertTrue(invite.claim(now: t0, automation: false, blockingUI: false))
        XCTAssertFalse(invite.claim(now: t0.addingTimeInterval(60), automation: false, blockingUI: false))
        XCTAssertFalse(invite.claim(now: t0.addingTimeInterval(119 * 86_400), automation: false, blockingUI: false))
        XCTAssertTrue(invite.claim(now: t0.addingTimeInterval(120 * 86_400), automation: false, blockingUI: false))
    }

    func testNeverInTestsOrOverOtherUI() {
        XCTAssertFalse(StudioReviewNudge.isDue(hasDesignedWidget: true, lastAsked: nil, now: t0,
                                          automation: true, blockingUI: false))
        XCTAssertFalse(StudioReviewNudge.isDue(hasDesignedWidget: true, lastAsked: nil, now: t0,
                                          automation: false, blockingUI: true))
        XCTAssertFalse(StudioReviewNudge.isDue(hasDesignedWidget: true, lastAsked: t0, now: t0.addingTimeInterval(-60),
                                          automation: false, blockingUI: false), "Uhr zurückgestellt")
    }

    func testBlockedMomentDoesNotUseUpTheAsk() {
        let (invite, suite) = fresh()
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        invite.noteWidgetDesigned()
        XCTAssertFalse(invite.claim(now: t0, automation: false, blockingUI: true))
        XCTAssertNil(invite.lastAsked)
        XCTAssertTrue(invite.claim(now: t0, automation: false, blockingUI: false))
    }
}
