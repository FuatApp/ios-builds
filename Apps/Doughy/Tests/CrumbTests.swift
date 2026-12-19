import Foundation
import Testing
@testable import Doughy

/// Regel und Ablauf des Werbestreifens (ab 1.1, ATT-Ablauf ab 1.2). Kein SDK: `FakeBackend` zählt nur Aufrufe,
/// `Rig` spielt iOS (Tracking-Stand und Antwort auf den Dialog).
@MainActor
struct CrumbTests {

    // MARK: Konfiguration

    private static let goodInfo: [String: Any] = [
        CrumbConfig.switchKey: "levelplay",
        CrumbConfig.appKeyKey: "2987d1e85",
        CrumbConfig.unitKey: "51dzp5s674adlapc"
    ]

    @Test func completeInfoGivesConfig() {
        let config = CrumbConfig(info: Self.goodInfo)
        #expect(config?.appKey == "2987d1e85")
        #expect(config?.bannerUnit == "51dzp5s674adlapc")
    }

    @Test(arguments: ["off", "", "admob", "$(DOUGHY_CRUMB)"])
    func switchOtherThanLevelPlayMeansNoAds(_ value: String) {
        var info = Self.goodInfo
        info[CrumbConfig.switchKey] = value
        #expect(CrumbConfig(info: info) == nil)
    }

    @Test(arguments: ["PLATZHALTER", "todo", "  ", "$(KEY)", "xxx-placeholder"])
    func placeholderKeyMeansNoAds(_ value: String) {
        var info = Self.goodInfo
        info[CrumbConfig.appKeyKey] = value
        #expect(CrumbConfig(info: info) == nil)
    }

    @Test func missingUnitOrInfoMeansNoAds() {
        var info = Self.goodInfo
        info.removeValue(forKey: CrumbConfig.unitKey)
        #expect(CrumbConfig(info: info) == nil)
        #expect(CrumbConfig(info: nil) == nil)
    }

    // MARK: Regel

    @Test func networkBootsOnlyWhenEverythingHolds() {
        let config = CrumbConfig(info: Self.goodInfo)
        #expect(CrumbPolicy.mayBootNetwork(purchasesVerified: true, isPro: false, automation: false,
                                             config: config, tracking: .refused))
        #expect(CrumbPolicy.mayBootNetwork(purchasesVerified: true, isPro: false, automation: false,
                                             config: config, tracking: .allowed))
        #expect(!CrumbPolicy.mayBootNetwork(purchasesVerified: false, isPro: false, automation: false,
                                              config: config, tracking: .refused))
        #expect(!CrumbPolicy.mayBootNetwork(purchasesVerified: true, isPro: true, automation: false,
                                              config: config, tracking: .allowed))
        #expect(!CrumbPolicy.mayBootNetwork(purchasesVerified: true, isPro: false, automation: true,
                                              config: config, tracking: .refused))
        #expect(!CrumbPolicy.mayBootNetwork(purchasesVerified: true, isPro: false, automation: false,
                                              config: nil, tracking: .refused))
        #expect(!CrumbPolicy.mayBootNetwork(purchasesVerified: true, isPro: false, automation: false,
                                              config: config, tracking: .undecided),
                "Vor der iOS-Antwort startet kein SDK")
    }

    @Test func stripNeverForProOrBeforePurchaseCheck() {
        #expect(!CrumbPolicy.showsStrip(purchasesVerified: true, isPro: true, automation: false,
                                          hasNetwork: true, mockSlot: true))
        #expect(!CrumbPolicy.showsStrip(purchasesVerified: false, isPro: false, automation: false,
                                          hasNetwork: true, mockSlot: false))
        #expect(!CrumbPolicy.showsStrip(purchasesVerified: true, isPro: false, automation: true,
                                          hasNetwork: true, mockSlot: false))
        #expect(CrumbPolicy.showsStrip(purchasesVerified: true, isPro: false, automation: true,
                                         hasNetwork: false, mockSlot: true))
        #expect(CrumbPolicy.showsStrip(purchasesVerified: true, isPro: false, automation: false,
                                         hasNetwork: true, mockSlot: false))
    }

    @Test func systemPromptOnlyForActiveFreeUndecided() {
        func ask(active: Bool = true, verified: Bool = true, pro: Bool = false, automation: Bool = false,
                 network: Bool = true, tracking: CrumbTracking = .undecided) -> Bool {
            CrumbPolicy.mayPromptTracking(appActive: active, purchasesVerified: verified, isPro: pro,
                                          automation: automation, hasNetwork: network, tracking: tracking)
        }
        #expect(ask())
        #expect(!ask(active: false), "Im Hintergrund zeigt iOS nichts")
        #expect(!ask(verified: false))
        #expect(!ask(pro: true))
        #expect(!ask(automation: true))
        #expect(!ask(network: false))
        #expect(!ask(tracking: .allowed))
        #expect(!ask(tracking: .refused))
    }

    @Test func personalAdsOnlyWithAllowedTracking() {
        #expect(CrumbPolicy.personalAds(tracking: .allowed, consent: nil))
        #expect(CrumbPolicy.personalAds(tracking: .allowed, consent: .personal))
        #expect(!CrumbPolicy.personalAds(tracking: .allowed, consent: .neutral))
        #expect(!CrumbPolicy.personalAds(tracking: .refused, consent: .personal))
        #expect(!CrumbPolicy.personalAds(tracking: .undecided, consent: .personal))
    }

    // MARK: Ablauf

    @Test func nothingVisibleBeforePurchaseCheck() {
        let rig = Rig(pro: false)
        #expect(rig.controller.stage == .off)
        #expect(!rig.controller.offersSettings)
        #expect(rig.backend.boots == 0)
    }

    /// App Review 19.12.2026 (2.1, Schwester-App): Der iOS-Dialog muss gleich nach dem Onboarding
    /// kommen, ohne dass jemand erst einen Reiter öffnen oder etwas antippen muss.
    @Test func freeLaunchAsksSystemFirstThenBoots() async {
        let rig = Rig(pro: false, systemAnswer: .allowed)
        await rig.controller.prepare()
        #expect(rig.controller.stage == .waitingForSystem)
        #expect(rig.backend.boots == 0, "SDK darf vor der iOS-Antwort nicht starten")

        await rig.controller.ovenWarm(appActive: true)
        #expect(rig.prompts == 1)
        #expect(rig.events == ["purchases", "prompt", "boot"])
        #expect(rig.backend.lastPersonal == true)
        #expect(rig.controller.stage == .live(unit: "51dzp5s674adlapc"))

        await rig.controller.ovenWarm(appActive: true)
        #expect(rig.prompts == 1, "Kein zweiter Dialog bei Rückkehr in die App")
        #expect(rig.backend.boots == 1)
    }

    @Test func refusedTrackingBootsWithGeneralAds() async {
        let rig = Rig(pro: false, systemAnswer: .refused)
        await rig.controller.prepare()
        await rig.controller.ovenWarm(appActive: true)
        #expect(rig.prompts == 1)
        #expect(rig.backend.lastPersonal == false)
    }

    @Test func inactiveAppDoesNotPromptAndCatchesUpOnActivation() async {
        let rig = Rig(pro: false, systemAnswer: .refused)
        await rig.controller.prepare()
        await rig.controller.ovenWarm(appActive: false)
        #expect(rig.prompts == 0)
        #expect(rig.backend.boots == 0)
        await rig.controller.ovenWarm(appActive: true)
        #expect(rig.prompts == 1)
        #expect(rig.backend.boots == 1)
    }

    /// iOS zeigt den Dialog still nicht (Stand bleibt „nicht entschieden"): nichts gilt als erledigt,
    /// kein SDK-Start, beim nächsten Aktivwerden wird erneut gefragt.
    @Test func silentSystemDialogKeepsSDKOffAndAsksAgain() async {
        let rig = Rig(pro: false, systemAnswer: .undecided)
        await rig.controller.prepare()
        await rig.controller.ovenWarm(appActive: true)
        #expect(rig.prompts == 1)
        #expect(rig.backend.boots == 0)
        #expect(rig.controller.stage == .waitingForSystem)

        rig.systemAnswer = .refused
        await rig.controller.ovenWarm(appActive: true)
        #expect(rig.prompts == 2)
        #expect(rig.backend.boots == 1)
        #expect(rig.backend.lastPersonal == false)
    }

    @Test func alreadyDecidedSkipsPromptAndBoots() async {
        let rig = Rig(pro: false, tracking: .allowed)
        await rig.controller.prepare()
        #expect(rig.backend.boots == 1)
        await rig.controller.ovenWarm(appActive: true)
        #expect(rig.prompts == 0, "iOS hat schon entschieden: kein Dialog")
    }

    @Test func subscriberNeverPromptsNorBoots() async {
        let rig = Rig(pro: true, systemAnswer: .allowed)
        await rig.controller.prepare()
        await rig.controller.ovenWarm(appActive: true)
        #expect(rig.controller.stage == .off)
        #expect(!rig.controller.offersSettings)
        #expect(rig.backend.boots == 0)
        #expect(rig.prompts == 0)
    }

    @Test func purchaseRemovesStripAndNextLaunchSkipsSDK() async {
        let rig = Rig(pro: false, tracking: .refused)
        await rig.controller.prepare()
        #expect(rig.controller.stage == .live(unit: "51dzp5s674adlapc"))

        await rig.controller.purchaseStateChanged(isPro: true)
        #expect(rig.controller.stage == .off)
        #expect(!rig.controller.offersSettings)

        // Nächster Start: Kaufprüfung ergibt Pro (Kauf oder Wiederherstellen) → kein SDK, kein Dialog.
        let next = Rig(pro: true, store: rig.store)
        await next.controller.prepare()
        await next.controller.ovenWarm(appActive: true)
        #expect(next.controller.stage == .off)
        #expect(next.backend.boots == 0)
        #expect(next.prompts == 0)
    }

    /// Kaufprüfung kommt lokal; der Dialog wartet nur auf sie, nie auf Produktpreise.
    @Test func purchaseCheckRunsBeforePrompt() async {
        let rig = Rig(pro: false, systemAnswer: .refused)
        await rig.controller.ovenWarm(appActive: true)
        #expect(rig.prompts == 0, "Vor der Kaufprüfung kein Dialog")
        await rig.controller.prepare()
        await rig.controller.ovenWarm(appActive: true)
        #expect(rig.events == ["purchases", "prompt", "boot"])
    }

    @Test func failedBootHidesStripWithoutRetryLoop() async {
        let rig = Rig(pro: false, tracking: .refused, bootSucceeds: false)
        await rig.controller.prepare()
        #expect(rig.controller.stage == .off)
        await rig.controller.ovenWarm(appActive: true)
        #expect(rig.backend.boots == 1)
    }

    @Test func settingsSwitchOnlyNarrowsPersonalAds() async {
        let rig = Rig(pro: false, tracking: .allowed)
        await rig.controller.prepare()
        #expect(rig.backend.lastPersonal == true)
        rig.controller.setInterestAds(false)
        #expect(rig.backend.consentUpdates == [false])
        #expect(rig.store.string(forKey: CrumbController.consentKey) == "neutral")
        rig.controller.setInterestAds(true)
        #expect(rig.backend.consentUpdates == [false, true])

        let refused = Rig(pro: false, tracking: .refused)
        await refused.controller.prepare()
        refused.controller.setInterestAds(true)
        #expect(!refused.controller.personalAds, "Ohne „Erlauben“ in iOS bleibt die Werbung allgemein")
        #expect(refused.backend.consentUpdates.isEmpty)
    }

    @Test func trackingChangedInSystemSettingsReachesRunningSDK() async {
        let rig = Rig(pro: false, tracking: .allowed)
        await rig.controller.prepare()
        rig.tracking = .refused
        await rig.controller.ovenWarm(appActive: true)
        #expect(rig.backend.consentUpdates == [false])
        #expect(rig.backend.boots == 1)
    }

    /// Wer in 1.1 am Streifen „allgemein“ gewählt hat, bekommt auch nach „Erlauben“ keine passende Werbung.
    @Test func earlierGeneralChoiceIsKept() async {
        let rig = Rig(pro: false, savedConsent: .neutral, systemAnswer: .allowed)
        await rig.controller.prepare()
        await rig.controller.ovenWarm(appActive: true)
        #expect(rig.backend.lastPersonal == false)
    }

    @Test func automationNeverPromptsNorBoots() async {
        let rig = Rig(pro: false, automation: true, systemAnswer: .allowed)
        await rig.controller.prepare()
        await rig.controller.ovenWarm(appActive: true)
        #expect(rig.controller.stage == .off)
        #expect(rig.backend.boots == 0)
        #expect(rig.prompts == 0)
    }

    @Test func mockSlotShowsPlaceholderWithoutSDKOrPrompt() async {
        let rig = Rig(pro: false, automation: true, mockSlot: true, withBackend: false,
                      systemAnswer: .allowed)
        await rig.controller.prepare()
        await rig.controller.ovenWarm(appActive: true)
        #expect(rig.controller.stage == .mock)
        #expect(rig.prompts == 0)
    }
}

// MARK: - Testgerüst

@MainActor
private final class FakeBackend: CrumbBackend {
    var boots = 0
    var lastPersonal: Bool?
    var consentUpdates: [Bool] = []
    var succeeds = true
    var onBoot: () -> Void = {}

    func boot(appKey: String, personal: Bool) async -> Bool {
        boots += 1
        lastPersonal = personal
        onBoot()
        return succeeds
    }

    func updateConsent(personal: Bool) {
        consentUpdates.append(personal)
    }
}

/// Spielt iOS: `tracking` ist der aktuelle ATT-Stand, `systemAnswer` das Ergebnis des Dialogs.
@MainActor
private final class Rig {
    let backend = FakeBackend()
    let store: UserDefaults
    var tracking: CrumbTracking
    var systemAnswer: CrumbTracking
    var prompts = 0
    var events: [String] = []
    private(set) var controller: CrumbController!

    init(pro: Bool,
         savedConsent: CrumbConsent? = nil,
         store: UserDefaults? = nil,
         tracking: CrumbTracking = .undecided,
         bootSucceeds: Bool = true,
         automation: Bool = false,
         mockSlot: Bool = false,
         withBackend: Bool = true,
         systemAnswer: CrumbTracking = .refused) {
        let defaults = store ?? UserDefaults(suiteName: "doughy.crumb.tests.\(UUID().uuidString)")!
        self.store = defaults
        self.tracking = tracking
        self.systemAnswer = systemAnswer
        if let savedConsent {
            defaults.set(savedConsent.rawValue, forKey: CrumbController.consentKey)
        }
        backend.succeeds = bootSucceeds
        backend.onBoot = { [unowned self] in events.append("boot") }
        controller = CrumbController(
            config: CrumbConfig(info: [
                CrumbConfig.switchKey: "levelplay",
                CrumbConfig.appKeyKey: "2987d1e85",
                CrumbConfig.unitKey: "51dzp5s674adlapc"
            ]),
            automation: automation,
            mockSlot: mockSlot,
            store: defaults,
            backend: withBackend ? backend : nil,
            verifyPurchases: { [unowned self] in
                events.append("purchases")
                return pro
            },
            trackingNow: { [unowned self] in self.tracking },
            requestTracking: { [unowned self] in
                self.prompts += 1
                self.events.append("prompt")
                if self.tracking == .undecided { self.tracking = self.systemAnswer }
            })
    }
}
