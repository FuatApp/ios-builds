import XCTest
@testable import Krempel

/// Attrappe des Werbe-SDKs: zählt Aufrufe, zeigt nichts.
@MainActor
final class FakeHoardingService: HoardingService {
    var starts = 0
    var consents: [Bool] = []
    var startedTailored: Bool?
    var interstitialReady = true
    var rewardedReady = true
    var interstitialShows = 0
    var rewardedShows = 0
    var rewardEarned = true
    var prepared = 0

    func start(appKey: String, tailored: Bool, done: @escaping @MainActor (Bool) -> Void) {
        starts += 1
        startedTailored = tailored
        done(true)
    }

    func updateConsent(tailored: Bool) { consents.append(tailored) }

    func prepare(interstitialUnit: String?, rewardedUnit: String?, changed: @escaping @MainActor () -> Void) {
        prepared += 1
        changed()
    }

    func showInterstitial(closed: @escaping @MainActor () -> Void) -> Bool {
        guard interstitialReady else { return false }
        interstitialShows += 1
        closed()
        return true
    }

    func showRewarded(finished: @escaping @MainActor (Bool) -> Void) -> Bool {
        guard rewardedReady else { return false }
        rewardedShows += 1
        finished(rewardEarned)
        return true
    }
}

@MainActor
final class AppHoardingTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite: String!
    private var trackingAsked = 0
    private var tracking: TrackingState = .notDetermined
    /// Was die Attrappe der iOS-Abfrage als Antwort setzt.
    private var trackingAnswer: TrackingState = .denied
    private var now = Date(timeIntervalSince1970: 1_800_000_000)

    private let setup = HoardingSetup(vendor: "levelplay", appKey: "key1", bannerUnit: "banner1",
                                      interstitialUnit: "inter1", rewardedUnit: "reward1")
    private let liveRun = HoardingRun(arguments: [], environment: [:])

    override func setUp() {
        super.setUp()
        suite = "krempel.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        trackingAsked = 0
        tracking = .notDetermined
        trackingAnswer = .denied
        now = Date(timeIntervalSince1970: 1_800_000_000)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func makeDesk(run: HoardingRun? = nil, service: FakeHoardingService?, setup: HoardingSetup?? = .none) -> HoardingDesk {
        let chosenSetup: HoardingSetup? = setup ?? self.setup
        return HoardingDesk(setup: chosenSetup,
                            run: run ?? liveRun,
                            store: defaults,
                            service: service,
                            requestTracking: { [unowned self] in
                                self.trackingAsked += 1
                                self.tracking = self.trackingAnswer
                            },
                            trackingState: { [unowned self] in self.tracking },
                            clock: { [unowned self] in self.now })
    }

    // MARK: Einrichtung

    func testSetupRejectsPlaceholdersAndOff() {
        XCTAssertNil(HoardingSetup(vendor: "off", appKey: "a", bannerUnit: "b", interstitialUnit: nil, rewardedUnit: nil))
        XCTAssertNil(HoardingSetup(vendor: "levelplay", appKey: "PLATZHALTER", bannerUnit: "b", interstitialUnit: nil, rewardedUnit: nil))
        XCTAssertNil(HoardingSetup(vendor: "levelplay", appKey: "$(KEY)", bannerUnit: "b", interstitialUnit: nil, rewardedUnit: nil))
        XCTAssertNil(HoardingSetup(vendor: "levelplay", appKey: "a", bannerUnit: " ", interstitialUnit: nil, rewardedUnit: nil))
        let partial = HoardingSetup(vendor: "LevelPlay", appKey: "a", bannerUnit: "b",
                                    interstitialUnit: "PLATZHALTER", rewardedUnit: "r")
        XCTAssertEqual(partial?.interstitialUnit, nil)
        XCTAssertEqual(partial?.rewardedUnit, "r")
    }

    func testInfoPlistCarriesConfiguredStall() {
        let setup = HoardingSetup(info: Bundle.main.infoDictionary)
        XCTAssertNotNil(setup, "KrempelStall-Schlüssel fehlen oder sind Platzhalter")
    }

    // MARK: Testläufe

    func testAutomationNeverStartsSDK() async {
        let service = FakeHoardingService()
        let run = HoardingRun(arguments: ["-krempelUITest"], environment: [:])
        XCTAssertTrue(run.automated)
        let desk = makeDesk(run: run, service: service)
        desk.ownershipChecked(pro: false)
        await desk.acknowledge()
        XCTAssertEqual(service.starts, 0)
        XCTAssertEqual(trackingAsked, 0, "In Testläufen nie ATT")
        XCTAssertEqual(desk.phase, .hidden)
    }

    func testXCTestEnvironmentCountsAsAutomation() {
        let run = HoardingRun(arguments: [], environment: ["XCTestConfigurationFilePath": "/tmp/x"])
        XCTAssertTrue(run.automated)
        XCTAssertFalse(HoardingRules.maySpinUp(pro: false, ownershipChecked: true, automated: true,
                                               setup: setup, acknowledged: true))
    }

    func testDummySlotOnlyWithFlagAndNeverInScreenshots() {
        XCTAssertTrue(HoardingRun(arguments: ["-krempelUITest", "-krempelAdSlot"], environment: [:]).showsDummy)
        XCTAssertFalse(HoardingRun(arguments: ["-krempelScreenshots", "-krempelAdSlot"], environment: [:]).showsDummy)
        XCTAssertFalse(HoardingRun(arguments: ["-krempelAdSlot"], environment: [:]).showsDummy)
    }

    // MARK: Hinweis vor ATT (5.1.1(iv): keine eigene Ja/Nein-Frage)

    func testNoticeComesFirstAndSDKWaits() {
        let service = FakeHoardingService()
        let desk = makeDesk(service: service)
        desk.ownershipChecked(pro: false)
        XCTAssertEqual(desk.phase, .asking)
        XCTAssertEqual(service.starts, 0, "Ohne Weiter startet kein SDK")
        XCTAssertEqual(trackingAsked, 0, "ATT erst nach Weiter")
    }

    func testContinueAlwaysAsksTracking() async {
        let service = FakeHoardingService()
        let desk = makeDesk(service: service)
        desk.ownershipChecked(pro: false)
        await desk.acknowledge()
        XCTAssertEqual(trackingAsked, 1, "Weiter -> immer die iOS-Abfrage")
        XCTAssertEqual(service.starts, 1)
        XCTAssertEqual(service.startedTailored, false, "Abgelehnt -> allgemein")
        await desk.acknowledge()
        XCTAssertEqual(trackingAsked, 1, "Schon beantwortet -> keine zweite Abfrage")
    }

    func testPersonalizedOnlyWhenATTAuthorized() async {
        let service = FakeHoardingService()
        trackingAnswer = .authorized
        let desk = makeDesk(service: service)
        desk.ownershipChecked(pro: false)
        await desk.acknowledge()
        XCTAssertEqual(service.startedTailored, true, "ATT erlaubt -> personalisiert")
        XCTAssertEqual(desk.tracking, .authorized)
        // Später in den iOS-Einstellungen widerrufen.
        tracking = .denied
        desk.refreshTracking()
        XCTAssertEqual(service.consents.last, false)
        XCTAssertEqual(desk.tracking, .denied)
        XCTAssertTrue(HoardingRules.tailoredAllowed(tracking: .authorized))
        for state in [TrackingState.denied, .restricted, .notDetermined] {
            XCTAssertFalse(HoardingRules.tailoredAllowed(tracking: state), "\(state)")
        }
    }

    func testTrackingRulesNeverInTestsProOrUnconfigured() {
        XCTAssertTrue(HoardingRules.asksTracking(tracking: .notDetermined, automated: false, pro: false, configured: true))
        XCTAssertFalse(HoardingRules.asksTracking(tracking: .denied, automated: false, pro: false, configured: true))
        XCTAssertFalse(HoardingRules.asksTracking(tracking: .notDetermined, automated: true, pro: false, configured: true))
        XCTAssertFalse(HoardingRules.asksTracking(tracking: .notDetermined, automated: false, pro: true, configured: true))
        XCTAssertFalse(HoardingRules.asksTracking(tracking: .notDetermined, automated: false, pro: false, configured: false))
    }

    func testNothingBeforeOwnershipCheck() async {
        let service = FakeHoardingService()
        let desk = makeDesk(service: service)
        await desk.acknowledge()
        XCTAssertEqual(service.starts, 0, "Erst nach der StoreKit-Prüfung")
        XCTAssertEqual(desk.phase, .hidden)
    }

    // MARK: Pro

    func testProNeverSeesAds() async {
        let service = FakeHoardingService()
        let desk = makeDesk(service: service)
        desk.ownershipChecked(pro: true)
        await desk.acknowledge()
        XCTAssertEqual(service.starts, 0)
        XCTAssertEqual(trackingAsked, 0, "Pro: keine ATT-Abfrage")
        XCTAssertEqual(desk.phase, .hidden)
        XCTAssertFalse(desk.offersPreference)
        for spot in HoardingSpot.allCases {
            XCTAssertFalse(desk.bannerVisible(at: spot))
        }
        desk.runFinished()
        desk.runFinished()
        XCTAssertEqual(service.interstitialShows, 0)
        XCTAssertEqual(desk.refillOffer(shopping: true, rerollUsed: false, pro: true), .free)
    }

    func testPurchaseHidesEverything() async {
        let service = FakeHoardingService()
        let desk = makeDesk(service: service)
        desk.ownershipChecked(pro: false)
        await desk.acknowledge()
        XCTAssertTrue(desk.bannerVisible(at: .start))
        desk.proChanged(true)
        XCTAssertEqual(desk.phase, .hidden)
        XCTAssertFalse(desk.bannerVisible(at: .start))
        XCTAssertFalse(desk.rewardedReady)
    }

    func testProPreviewFlagActsAsPro() {
        let run = HoardingRun(arguments: ["-krempelUITest", "-krempelAdSlot", "-krempelProPreview"], environment: [:])
        let desk = makeDesk(run: run, service: nil)
        desk.ownershipChecked(pro: false)
        XCTAssertEqual(desk.phase, .hidden)
    }

    // MARK: Bannerplätze

    func testBannerOnlyOnStartAndBook() async {
        let allowed = HoardingSpot.allCases.filter { $0.carriesBanner }
        XCTAssertEqual(Set(allowed), [.start, .book])
        let service = FakeHoardingService()
        let desk = makeDesk(service: service)
        desk.ownershipChecked(pro: false)
        await desk.acknowledge()
        XCTAssertEqual(desk.phase, .showing(unit: "banner1"))
        for spot in HoardingSpot.allCases {
            XCTAssertEqual(desk.bannerVisible(at: spot), spot == .start || spot == .book, "\(spot)")
        }
    }

    // MARK: Vollbild-Takt

    func testInterstitialOnlyOnRunEnd() {
        for spot in HoardingSpot.allCases where spot != .runEnd {
            XCTAssertFalse(HoardingRules.interstitialDue(spot: spot, pro: false, runsSinceLast: 9,
                                                         lastShown: nil, now: now), "\(spot)")
        }
        XCTAssertTrue(HoardingRules.interstitialDue(spot: .runEnd, pro: false, runsSinceLast: 2,
                                                    lastShown: nil, now: now))
    }

    func testInterstitialEverySecondRunAndThreeMinutes() async {
        let service = FakeHoardingService()
        let desk = makeDesk(service: service)
        desk.ownershipChecked(pro: false)
        await desk.acknowledge()

        desk.runFinished()
        XCTAssertEqual(service.interstitialShows, 0, "Erster Lauf: kein Vollbild")
        desk.runFinished()
        XCTAssertEqual(service.interstitialShows, 1, "Zweiter Lauf: Vollbild")
        // Zwei weitere Läufe, aber erst 2 Minuten später → nichts.
        now = now.addingTimeInterval(60)
        desk.runFinished()
        now = now.addingTimeInterval(60)
        desk.runFinished()
        XCTAssertEqual(service.interstitialShows, 1, "Unter 3 min: kein Vollbild")
        now = now.addingTimeInterval(61)
        desk.runFinished()
        XCTAssertEqual(service.interstitialShows, 2, "Nach 3 min und ≥ 2 Läufen wieder")
        desk.runFinished()
        XCTAssertEqual(service.interstitialShows, 2, "Direkt danach: erst ein Lauf seit dem letzten")
    }

    func testLedgerSurvivesRestart() async {
        let service = FakeHoardingService()
        let first = makeDesk(service: service)
        first.ownershipChecked(pro: false)
        await first.acknowledge()
        first.runFinished()
        let second = makeDesk(service: service)
        XCTAssertEqual(second.ledger.runsSinceLast, 1)
        XCTAssertTrue(second.acknowledged, "Hinweis bleibt bestätigt")
    }

    func testNoInterstitialWithoutReadyAd() async {
        let service = FakeHoardingService()
        service.interstitialReady = false
        let desk = makeDesk(service: service)
        desk.ownershipChecked(pro: false)
        await desk.acknowledge()
        desk.runFinished()
        desk.runFinished()
        XCTAssertEqual(service.interstitialShows, 0)
        XCTAssertEqual(desk.ledger.runsSinceLast, 2, "Takt zählt weiter, nichts wird zurückgesetzt")
    }

    // MARK: Belohnungsvideo

    func testRefillRules() {
        XCTAssertEqual(HoardingRules.refillOffer(pro: false, shopping: true, rerollUsed: false, videoReady: true), .video)
        XCTAssertEqual(HoardingRules.refillOffer(pro: false, shopping: true, rerollUsed: false, videoReady: false), .none)
        XCTAssertEqual(HoardingRules.refillOffer(pro: false, shopping: true, rerollUsed: true, videoReady: true), .none,
                       "Einmal pro Markttag")
        XCTAssertEqual(HoardingRules.refillOffer(pro: false, shopping: false, rerollUsed: false, videoReady: true), .none,
                       "Nur im Einkauf")
        XCTAssertEqual(HoardingRules.refillOffer(pro: true, shopping: true, rerollUsed: false, videoReady: false), .free)
    }

    func testRewardedGrantsOnlyWhenEarned() async {
        let service = FakeHoardingService()
        let desk = makeDesk(service: service)
        desk.ownershipChecked(pro: false)
        await desk.acknowledge()
        XCTAssertEqual(desk.refillOffer(shopping: true, rerollUsed: false, pro: false), .video)
        var granted: [Bool] = []
        desk.playRewarded { granted.append($0) }
        service.rewardEarned = false
        desk.playRewarded { granted.append($0) }
        XCTAssertEqual(granted, [true, false])
        XCTAssertEqual(service.rewardedShows, 2)
    }

    func testRewardedUnavailableInAutomation() {
        let run = HoardingRun(arguments: ["-krempelUITest", "-krempelAdSlot"], environment: [:])
        let desk = makeDesk(run: run, service: nil)
        desk.ownershipChecked(pro: false)
        XCTAssertEqual(desk.refillOffer(shopping: true, rerollUsed: false, pro: false), .none)
        var granted: [Bool] = []
        desk.playRewarded { granted.append($0) }
        XCTAssertEqual(granted, [false])
    }
}
