import XCTest
@testable import SideLedger

/// Attrappe für das Werbe-SDK: zählt Starts und Freigabe-Änderungen, lädt nie etwas.
@MainActor
private final class RecordingBridge: AdSDKBridge {
    var bootCount = 0
    var lastBootPersonalized: Bool?
    var personalizationUpdates: [Bool] = []
    var bootResult = true

    func boot(appKey: String, personalized: Bool) async -> Bool {
        bootCount += 1
        lastBootPersonalized = personalized
        return bootResult
    }

    func applyPersonalization(_ personalized: Bool) {
        personalizationUpdates.append(personalized)
    }
}

// MARK: - Reine Regel (AdPolicy, AdNetworkConfig, AdLaunchContext)

final class AdPolicyTests: XCTestCase {
    private let real = AdLaunchContext(isAutomated: false, showsStub: false, simulatesOwner: false)

    override func setUp() {
        super.setUp()
        executionTimeAllowance = 60
    }

    func testConfigNeedsNetworkKeyAndUnit() {
        XCTAssertNotNil(AdNetworkConfig(network: "levelplay", appKey: "k1", bannerUnit: "u1"))
        XCTAssertNotNil(AdNetworkConfig(network: " LevelPlay ", appKey: "k1", bannerUnit: "u1"))
        XCTAssertNil(AdNetworkConfig(network: "off", appKey: "k1", bannerUnit: "u1"), "„off“ heißt werbefrei")
        XCTAssertNil(AdNetworkConfig(network: nil, appKey: "k1", bannerUnit: "u1"))
        XCTAssertNil(AdNetworkConfig(network: "admob", appKey: "k1", bannerUnit: "u1"))
        XCTAssertNil(AdNetworkConfig(network: "levelplay", appKey: " ", bannerUnit: "u1"))
        XCTAssertNil(AdNetworkConfig(network: "levelplay", appKey: "k1", bannerUnit: nil))
    }

    func testPlaceholdersMeanNoAds() {
        XCTAssertNil(AdNetworkConfig(network: "levelplay", appKey: "PLATZHALTER", bannerUnit: "u1"))
        XCTAssertNil(AdNetworkConfig(network: "levelplay", appKey: "$(LEDGER_AD_KEY)", bannerUnit: "u1"))
        XCTAssertNil(AdNetworkConfig(network: "levelplay", appKey: "k1", bannerUnit: "todo"))
    }

    func testShippedInfoPlistCarriesLevelPlaySetup() {
        let config = AdNetworkConfig(infoDictionary: Bundle.main.infoDictionary)
        XCTAssertEqual(config?.appKey, "2987e3e2d")
        XCTAssertEqual(config?.bannerUnit, "4imrkpq37e6a0pii")
    }

    func testOwnershipCoversEverySideLedgerProduct() {
        XCTAssertTrue(AdPolicy.ownsFullVersion(activeProductIDs: ["de.appsjedewoche.sideledger.pro.yearly"]))
        XCTAssertTrue(AdPolicy.ownsFullVersion(activeProductIDs: ["de.appsjedewoche.sideledger.lifetime"]))
        XCTAssertFalse(AdPolicy.ownsFullVersion(activeProductIDs: []))
        XCTAssertFalse(AdPolicy.ownsFullVersion(activeProductIDs: ["de.appsjedewoche.belegtresor.pro.yearly"]))
    }

    func testLaunchContextFromArguments() {
        let user = AdLaunchContext(arguments: ["SideLedger"], environment: [:])
        XCTAssertFalse(user.isAutomated)
        XCTAssertFalse(user.showsStub)

        let screenshots = AdLaunchContext(arguments: ["-uiScreenshots", "-adStub", "-adOwner"], environment: [:])
        XCTAssertTrue(screenshots.isAutomated)
        XCTAssertFalse(screenshots.showsStub, "Screenshots bleiben werbefrei")
        XCTAssertFalse(screenshots.simulatesOwner)

        let uiTest = AdLaunchContext(arguments: ["-uitest", "-adStub", "-adOwner"], environment: [:])
        XCTAssertTrue(uiTest.isAutomated && uiTest.showsStub && uiTest.simulatesOwner)

        let userWithFlags = AdLaunchContext(arguments: ["-adStub", "-adOwner"], environment: [:])
        XCTAssertFalse(userWithFlags.showsStub, "Test-Schalter wirken nur unter -uitest")
        XCTAssertFalse(userWithFlags.simulatesOwner)

        XCTAssertTrue(AdLaunchContext(arguments: [], environment: ["XCTestConfigurationFilePath": "x"]).isAutomated)
    }

    func testSlotOnlyAfterPurchaseCheckAndNeverForOwners() {
        XCTAssertFalse(AdPolicy.slotAllowed(purchasesVerified: false, ownsFullVersion: false, context: real, configured: true))
        XCTAssertTrue(AdPolicy.slotAllowed(purchasesVerified: true, ownsFullVersion: false, context: real, configured: true))
        XCTAssertFalse(AdPolicy.slotAllowed(purchasesVerified: true, ownsFullVersion: true, context: real, configured: true))
        XCTAssertFalse(AdPolicy.slotAllowed(purchasesVerified: true, ownsFullVersion: false, context: real, configured: false))
        let automated = AdLaunchContext(isAutomated: true, showsStub: false, simulatesOwner: false)
        XCTAssertFalse(AdPolicy.slotAllowed(purchasesVerified: true, ownsFullVersion: false, context: automated, configured: true))
    }

    func testSDKNeedsEveryCondition() {
        XCTAssertTrue(AdPolicy.sdkMayStart(purchasesVerified: true, ownsFullVersion: false, context: real,
                                           configured: true, primerDone: true))
        XCTAssertFalse(AdPolicy.sdkMayStart(purchasesVerified: true, ownsFullVersion: false, context: real,
                                            configured: true, primerDone: false), "Erst Hinweis, dann SDK")
        XCTAssertFalse(AdPolicy.sdkMayStart(purchasesVerified: false, ownsFullVersion: false, context: real,
                                            configured: true, primerDone: true), "Erst Kaufprüfung, dann SDK")
        XCTAssertFalse(AdPolicy.sdkMayStart(purchasesVerified: true, ownsFullVersion: true, context: real,
                                            configured: true, primerDone: true))
        let stub = AdLaunchContext(isAutomated: true, showsStub: true, simulatesOwner: false)
        XCTAssertFalse(AdPolicy.sdkMayStart(purchasesVerified: true, ownsFullVersion: false, context: stub,
                                            configured: true, primerDone: true), "UI-Test-Attrappe startet nie das SDK")
    }

    func testSystemDialogOnlyWhileIOSHasNotAsked() {
        XCTAssertTrue(AdPolicy.systemAskDue(.pendingSystemAsk, automated: false, owner: false))
        XCTAssertFalse(AdPolicy.systemAskDue(.shared, automated: false, owner: false), "iOS hat schon entschieden")
        XCTAssertFalse(AdPolicy.systemAskDue(.notShared, automated: false, owner: false), "iOS hat schon entschieden")
        XCTAssertFalse(AdPolicy.systemAskDue(.pendingSystemAsk, automated: true, owner: false), "Tests fragen iOS nie")
        XCTAssertFalse(AdPolicy.systemAskDue(.pendingSystemAsk, automated: false, owner: true), "Pro fragt nie")
    }

    func testTailoredAdsOnlyWithIOSPermission() {
        XCTAssertTrue(AdPolicy.tailoredAdsAllowed(.shared))
        XCTAssertFalse(AdPolicy.tailoredAdsAllowed(.notShared))
        XCTAssertFalse(AdPolicy.tailoredAdsAllowed(.pendingSystemAsk))
    }
}

// MARK: - Ablauf (BannerSlotModel)

@MainActor
final class BannerSlotModelTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!
    /// Simulierter iOS-Stand; `requestTracking` setzt ihn auf die Antwort im Dialog.
    private var iosStatus: LedgerAdIDStatus = .pendingSystemAsk
    private var dialogAnswer: LedgerAdIDStatus = .notShared
    private var dialogCount = 0

    override func setUp() async throws {
        try await super.setUp()
        executionTimeAllowance = 60
        suiteName = "sideledger.adtests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        iosStatus = .pendingSystemAsk
        dialogAnswer = .notShared
        dialogCount = 0
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        try await super.tearDown()
    }

    private func model(_ bridge: RecordingBridge?,
                       owned: [String] = [],
                       context: AdLaunchContext = AdLaunchContext(isAutomated: false, showsStub: false, simulatesOwner: false),
                       config: AdNetworkConfig? = AdNetworkConfig(network: "levelplay", appKey: "key", bannerUnit: "unit")) -> BannerSlotModel {
        BannerSlotModel(config: config, context: context, defaults: defaults, sdk: bridge,
                        activeProductIDs: { owned },
                        readAdIDStatus: { [unowned self] in self.iosStatus },
                        requestTracking: { [unowned self] in
                            self.dialogCount += 1
                            if self.iosStatus == .pendingSystemAsk { self.iosStatus = self.dialogAnswer }
                        })
    }

    /// Wartet, bis der SDK-Start (eigener Task auf dem MainActor) durchgelaufen ist.
    private func settle() async {
        for _ in 0..<5 { await Task.yield() }
    }

    func testNothingBeforePurchaseCheck() async {
        let bridge = RecordingBridge()
        let ads = model(bridge)
        XCTAssertEqual(ads.slot, .off)
        await ads.primerConfirmed()
        await settle()
        XCTAssertEqual(bridge.bootCount, 0, "Ohne Kaufprüfung startet nichts")
        XCTAssertEqual(dialogCount, 0, "Ohne Kaufprüfung fragt iOS nicht")
        XCTAssertFalse(ads.primerDone, "Hinweis ohne Werbeplatz zählt nicht")
        XCTAssertEqual(ads.slot, .off)
    }

    func testPrimerThenSystemDialogThenGenericBanner() async {
        let bridge = RecordingBridge()
        dialogAnswer = .notShared
        let ads = model(bridge)
        await ads.verifyPurchases()
        XCTAssertEqual(ads.slot, .adPrimer)
        XCTAssertEqual(bridge.bootCount, 0, "Kein SDK vor „Weiter“")
        XCTAssertEqual(dialogCount, 0, "Kein iOS-Dialog vor „Weiter“")

        await ads.primerConfirmed()
        await settle()
        XCTAssertEqual(dialogCount, 1, "Nach „Weiter“ fragt immer iOS")
        XCTAssertEqual(ads.adIDStatus, .notShared)
        XCTAssertEqual(bridge.bootCount, 1)
        XCTAssertEqual(bridge.lastBootPersonalized, false, "Abgelehnt → allgemeine Anzeigen")
        XCTAssertEqual(ads.slot, .live(bannerUnit: "unit"))
    }

    func testIOSPermissionMeansTailoredAds() async {
        let bridge = RecordingBridge()
        dialogAnswer = .shared
        let ads = model(bridge)
        await ads.verifyPurchases()
        await ads.primerConfirmed()
        await settle()
        XCTAssertEqual(dialogCount, 1)
        XCTAssertEqual(ads.adIDStatus, .shared)
        XCTAssertEqual(bridge.lastBootPersonalized, true)
    }

    func testNoSecondDialogWhenIOSAlreadyDecided() async {
        let bridge = RecordingBridge()
        iosStatus = .notShared
        let ads = model(bridge)
        await ads.verifyPurchases()
        await ads.primerConfirmed()
        await settle()
        XCTAssertEqual(dialogCount, 0, "iOS hat schon entschieden: kein Dialog")
        XCTAssertEqual(bridge.lastBootPersonalized, false)
        XCTAssertEqual(ads.slot, .live(bannerUnit: "unit"))
    }

    func testChangeInIOSSettingsReachesRunningSDK() async {
        let bridge = RecordingBridge()
        let ads = model(bridge)
        await ads.verifyPurchases()
        await ads.primerConfirmed()
        await settle()
        XCTAssertEqual(bridge.lastBootPersonalized, false)

        iosStatus = .shared // in den iOS-Einstellungen erlaubt
        ads.syncAdIDStatus()
        XCTAssertEqual(ads.adIDStatus, .shared)
        iosStatus = .notShared // wieder entzogen
        ads.syncAdIDStatus()
        ads.syncAdIDStatus() // unverändert → keine weitere Meldung
        XCTAssertEqual(bridge.personalizationUpdates, [true, false])
        XCTAssertEqual(bridge.bootCount, 1, "Änderung startet das SDK nicht neu")
    }

    func testStatusChangeBeforeSDKReadyIsNotPushed() async {
        let bridge = RecordingBridge()
        let ads = model(bridge)
        iosStatus = .shared
        ads.syncAdIDStatus()
        XCTAssertEqual(ads.adIDStatus, .shared, "Einstellungen zeigen den neuen iOS-Stand")
        XCTAssertTrue(bridge.personalizationUpdates.isEmpty, "SDK läuft noch nicht")
    }

    func testPrimerIsRemembered() async {
        let bridge = RecordingBridge()
        let first = model(bridge)
        await first.verifyPurchases()
        await first.primerConfirmed()
        let next = model(bridge)
        XCTAssertTrue(next.primerDone)
        await next.verifyPurchases()
        await settle()
        XCTAssertEqual(next.slot, .live(bannerUnit: "unit"), "Zweiter Start zeigt den Hinweis nicht erneut")
    }

    func testOwnerNeverStartsSDKOrAsksIOS() async {
        let bridge = RecordingBridge()
        defaults.set(true, forKey: BannerSlotModel.primerDefaultsKey)
        let ads = model(bridge, owned: ["de.appsjedewoche.sideledger.pro.monthly"])
        await ads.verifyPurchases()
        await ads.primerConfirmed()
        await settle()
        XCTAssertEqual(ads.slot, .off)
        XCTAssertFalse(ads.adSettingsVisible)
        XCTAssertEqual(bridge.bootCount, 0)
        XCTAssertEqual(dialogCount, 0, "Pro fragt nie nach der Werbe-ID")
    }

    func testPurchaseOrRestoreRemovesBannerImmediately() async {
        let bridge = RecordingBridge()
        let ads = model(bridge)
        await ads.verifyPurchases()
        await ads.primerConfirmed()
        await settle()
        XCTAssertEqual(ads.slot, .live(bannerUnit: "unit"))

        await ads.proStatusChanged(isPro: true)
        XCTAssertEqual(ads.slot, .off)
        XCTAssertFalse(ads.adSettingsVisible)

        // Nächster App-Start als Käufer (Restore liefert das Abo): SDK wird nie initialisiert.
        let bridgeAfter = RecordingBridge()
        let relaunch = model(bridgeAfter, owned: ["de.appsjedewoche.sideledger.pro.yearly"])
        await relaunch.verifyPurchases()
        await settle()
        XCTAssertEqual(bridgeAfter.bootCount, 0)
        XCTAssertEqual(relaunch.slot, .off)
    }

    func testProStatusFalseBeforeCheckChangesNothing() async {
        let bridge = RecordingBridge()
        let ads = model(bridge)
        await ads.proStatusChanged(isPro: false)
        XCTAssertEqual(ads.slot, .off, "Ohne Kaufprüfung kein Werbeplatz")
    }

    func testFailedStartHidesSlotWithoutRetryLoop() async {
        let bridge = RecordingBridge()
        bridge.bootResult = false
        let ads = model(bridge)
        await ads.verifyPurchases()
        await ads.primerConfirmed()
        await settle()
        XCTAssertEqual(ads.slot, .off)
        await ads.verifyPurchases()
        await settle()
        XCTAssertEqual(bridge.bootCount, 1, "Fehlstart wird nicht in Schleife wiederholt")
    }

    func testNoConfigMeansAdFree() async {
        let bridge = RecordingBridge()
        let ads = model(bridge, config: nil)
        await ads.verifyPurchases()
        XCTAssertEqual(ads.slot, .off)
        XCTAssertFalse(ads.adSettingsVisible)
    }

    func testBuildWithoutSDKIsAdFree() async {
        let ads = model(nil)
        await ads.verifyPurchases()
        XCTAssertEqual(ads.slot, .off, "Ohne verlinktes SDK kein Werbeplatz")
    }

    func testUITestStubNeverTouchesSDKOrIOS() async {
        let bridge = RecordingBridge()
        let stub = AdLaunchContext(isAutomated: true, showsStub: true, simulatesOwner: false)
        let ads = model(bridge, context: stub)
        await ads.verifyPurchases()
        XCTAssertEqual(ads.slot, .adPrimer)
        await ads.primerConfirmed()
        await settle()
        XCTAssertEqual(ads.slot, .stub)
        XCTAssertEqual(bridge.bootCount, 0)
        XCTAssertEqual(dialogCount, 0, "Tests fragen iOS nie")
    }

    func testUITestOwnerSeesNothing() async {
        let owner = AdLaunchContext(isAutomated: true, showsStub: true, simulatesOwner: true)
        let ads = model(RecordingBridge(), context: owner)
        await ads.verifyPurchases()
        XCTAssertEqual(ads.slot, .off)
    }

    func testLiveInstanceInTestHostRunsNoAdCode() {
        // Im Unit-Test-Host gilt XCTestConfigurationFilePath: kein SDK, kein Werbeplatz, keine Einstellungen.
        let live = BannerSlotModel.live()
        XCTAssertTrue(live.context.isAutomated)
        XCTAssertNotNil(live.config, "Ausgelieferte Info.plist trägt die Einrichtung")
        XCTAssertEqual(live.slot, .off)
        XCTAssertFalse(live.adSettingsVisible)
        XCTAssertEqual(live.adIDStatus, .pendingSystemAsk, "Tests lesen nie den echten iOS-Stand")
    }
}
