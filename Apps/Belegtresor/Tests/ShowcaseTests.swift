import XCTest
@testable import Belegtresor

/// Attrappe für das Werbe-SDK: zählt Starts und merkt sich die Datenschutz-Signale.
@MainActor
private final class TallyShowcaseSDK: ShowcaseSDK {
    var bootResult = true
    private(set) var boots: [(appKey: String, personalised: Bool)] = []
    private(set) var privacyUpdates: [Bool] = []

    func boot(appKey: String, personalised: Bool) async -> Bool {
        boots.append((appKey, personalised))
        return bootResult
    }

    func applyPrivacy(personalised: Bool) {
        privacyUpdates.append(personalised)
    }
}

/// Simuliertes iOS: merkt sich den ATT-Stand und was der Dialog antworten würde.
@MainActor
private final class FakeATT {
    var state: VaultAdIDPermission
    var dialogAnswer: VaultAdIDPermission
    private(set) var dialogs = 0
    /// Läuft, während der Dialog offen ist (z. B. Kauf in genau diesem Moment).
    var duringDialog: (@MainActor () -> Void)?
    /// Wie viele SDK-Starts es beim Öffnen des Dialogs schon gab (muss 0 sein).
    var bootsSoFar: @MainActor () -> Int = { 0 }
    private(set) var bootsSeenAtDialog: [Int] = []

    init(state: VaultAdIDPermission = .notAskedYet, dialogAnswer: VaultAdIDPermission = .withheld) {
        self.state = state
        self.dialogAnswer = dialogAnswer
    }

    func present() {
        dialogs += 1
        bootsSeenAtDialog.append(bootsSoFar())
        duringDialog?()
        // iOS zeigt den Dialog nur, solange es noch nicht gefragt hat.
        if state == .notAskedYet { state = dialogAnswer }
    }
}

final class ShowcaseRulesTests: XCTestCase {

    override func setUpWithError() throws {
        executionTimeAllowance = 60
    }

    func testOffSwitchEmptyAndPlaceholdersMeanAdFree() {
        XCTAssertNil(ShowcaseSetup(mode: "off", appKey: "2987e04a5", bannerID: "q20mdbba1rgbik08"))
        XCTAssertNil(ShowcaseSetup(mode: "levelplay", appKey: "", bannerID: "q20mdbba1rgbik08"))
        XCTAssertNil(ShowcaseSetup(mode: "levelplay", appKey: "PLATZHALTER", bannerID: "q20mdbba1rgbik08"))
        XCTAssertNil(ShowcaseSetup(mode: "levelplay", appKey: "2987e04a5", bannerID: "$(BANNER_ID)"))
        XCTAssertNil(ShowcaseSetup(mode: "levelplay", appKey: "2987e04a5", bannerID: nil))
        XCTAssertNil(ShowcaseSetup(mode: nil, appKey: "2987e04a5", bannerID: "q20mdbba1rgbik08"))
        let keys = ShowcaseSetup(mode: " LevelPlay ", appKey: " 2987e04a5 ", bannerID: "q20mdbba1rgbik08")
        XCTAssertEqual(keys?.appKey, "2987e04a5")
        XCTAssertEqual(keys?.bannerID, "q20mdbba1rgbik08")
    }

    /// Die Info.plist des Builds trägt die echte LevelPlay-Einrichtung.
    func testShippedInfoPlistIsConfigured() {
        let keys = ShowcaseSetup(infoPlist: Bundle(for: ShowcaseCoordinator.self).infoDictionary)
        XCTAssertEqual(keys?.appKey, "2987e04a5")
        XCTAssertEqual(keys?.bannerID, "q20mdbba1rgbik08")
    }

    func testSDKNeverBootsForOwnersAutomationBeforeCheckOrIntro() {
        let keys = ShowcaseSetup(mode: "levelplay", appKey: "k", bannerID: "b")
        XCTAssertTrue(ShowcaseRules.sdkLaunchAllowed(ownershipKnown: true, owner: false, automated: false,
                                                           keys: keys, introDone: true, permission: .withheld))
        XCTAssertFalse(ShowcaseRules.sdkLaunchAllowed(ownershipKnown: false, owner: false, automated: false,
                                                      keys: keys, introDone: true, permission: .withheld))
        XCTAssertFalse(ShowcaseRules.sdkLaunchAllowed(ownershipKnown: true, owner: true, automated: false,
                                                      keys: keys, introDone: true, permission: .withheld))
        XCTAssertFalse(ShowcaseRules.sdkLaunchAllowed(ownershipKnown: true, owner: false, automated: true,
                                                      keys: keys, introDone: true, permission: .withheld))
        XCTAssertFalse(ShowcaseRules.sdkLaunchAllowed(ownershipKnown: true, owner: false, automated: false,
                                                      keys: nil, introDone: true, permission: .withheld))
        XCTAssertFalse(ShowcaseRules.sdkLaunchAllowed(ownershipKnown: true, owner: false, automated: false,
                                                      keys: keys, introDone: false, permission: .withheld))
        // Gemerktes „Weiter“ ohne iOS-Antwort reicht nie für einen SDK-Start.
        XCTAssertFalse(ShowcaseRules.sdkLaunchAllowed(ownershipKnown: true, owner: false, automated: false,
                                                      keys: keys, introDone: true, permission: .notAskedYet))
    }

    func testStoredIntroOnlyKeptOnceIOSHasDecided() {
        XCTAssertFalse(ShowcaseRules.keepsStoredIntro(true, permission: .notAskedYet, automated: false))
        XCTAssertTrue(ShowcaseRules.keepsStoredIntro(true, permission: .withheld, automated: false))
        XCTAssertTrue(ShowcaseRules.keepsStoredIntro(true, permission: .granted, automated: false))
        XCTAssertFalse(ShowcaseRules.keepsStoredIntro(false, permission: .granted, automated: false))
        XCTAssertTrue(ShowcaseRules.keepsStoredIntro(true, permission: .notAskedYet, automated: true))
    }

    func testSystemPromptOnlyWhileUndecidedAndNeverForOwnersOrAutomation() {
        XCTAssertTrue(ShowcaseRules.needsSystemPrompt(.notAskedYet, automated: false, owner: false))
        XCTAssertFalse(ShowcaseRules.needsSystemPrompt(.granted, automated: false, owner: false))
        XCTAssertFalse(ShowcaseRules.needsSystemPrompt(.withheld, automated: false, owner: false))
        XCTAssertFalse(ShowcaseRules.needsSystemPrompt(.notAskedYet, automated: true, owner: false))
        XCTAssertFalse(ShowcaseRules.needsSystemPrompt(.notAskedYet, automated: false, owner: true))
    }

    func testPersonalisedOnlyWhenIOSGrants() {
        XCTAssertTrue(ShowcaseRules.allowsPersonalisedAds(.granted))
        XCTAssertFalse(ShowcaseRules.allowsPersonalisedAds(.withheld))
        XCTAssertFalse(ShowcaseRules.allowsPersonalisedAds(.notAskedYet))
    }

    func testSlotRule() {
        XCTAssertFalse(ShowcaseRules.showsSlot(ownershipKnown: false, owner: false, automated: false, configured: true, mock: false))
        XCTAssertFalse(ShowcaseRules.showsSlot(ownershipKnown: true, owner: true, automated: false, configured: true, mock: false))
        XCTAssertFalse(ShowcaseRules.showsSlot(ownershipKnown: true, owner: true, automated: true, configured: true, mock: true))
        XCTAssertTrue(ShowcaseRules.showsSlot(ownershipKnown: true, owner: false, automated: false, configured: true, mock: false))
        XCTAssertFalse(ShowcaseRules.showsSlot(ownershipKnown: true, owner: false, automated: true, configured: true, mock: false))
        XCTAssertTrue(ShowcaseRules.showsSlot(ownershipKnown: true, owner: false, automated: true, configured: false, mock: true))
        // Attrappe zählt nur unter Automation.
        XCTAssertFalse(ShowcaseRules.showsSlot(ownershipKnown: true, owner: false, automated: false, configured: false, mock: true))
    }
}

final class ShowcaseCoordinatorTests: XCTestCase {

    override func setUpWithError() throws {
        executionTimeAllowance = 60
    }

    @MainActor
    private func makeFlow(owner: Bool = false,
                          automated: Bool = false,
                          mock: Bool = false,
                          keys: ShowcaseSetup? = ShowcaseSetup(mode: "levelplay", appKey: "2987e04a5", bannerID: "q20mdbba1rgbik08"),
                          backend: TallyShowcaseSDK? = TallyShowcaseSDK(),
                          defaults: UserDefaults? = nil,
                          att: FakeATT = FakeATT()) -> ShowcaseCoordinator {
        let store = defaults ?? Self.freshDefaults()
        if let backend { att.bootsSoFar = { backend.boots.count } }
        return ShowcaseCoordinator(keys: keys, automated: automated, mock: mock, defaults: store, backend: backend,
                                   checkOwnership: { owner },
                                   readPermission: { att.state },
                                   requestTracking: { att.present() })
    }

    private static func freshDefaults() -> UserDefaults {
        let name = "showcase.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @MainActor
    func testNothingBeforePurchaseCheck() async {
        let backend = TallyShowcaseSDK()
        let flow = makeFlow(backend: backend)
        XCTAssertEqual(flow.stage, .off)
        flow.storeSignal(isPro: false)
        XCTAssertEqual(flow.stage, .off, "Ohne eigene Kaufprüfung kein Werbeplatz")
        XCTAssertTrue(backend.boots.isEmpty)
    }

    /// Kern von 5.1.1(iv): Nach der Erklärung kommt IMMER der iOS-Dialog, die App bietet keinen
    /// Weg, ihn zu überspringen.
    @MainActor
    func testIntroThenSystemDialogThenNeutralBanner() async {
        let backend = TallyShowcaseSDK()
        let att = FakeATT(dialogAnswer: .withheld)
        let flow = makeFlow(backend: backend, att: att)
        await flow.ownershipChecked()
        XCTAssertEqual(flow.stage, .intro)
        XCTAssertEqual(att.dialogs, 0, "Vor „Weiter“ kein iOS-Dialog")
        XCTAssertTrue(backend.boots.isEmpty, "Vor „Weiter“ startet das SDK nicht")

        await flow.introAccepted()
        await flow.bootTask?.value
        XCTAssertEqual(att.dialogs, 1, "Nach „Weiter“ fragt iOS")
        XCTAssertEqual(flow.permission, .withheld)
        XCTAssertEqual(flow.stage, .live(bannerID: "q20mdbba1rgbik08"))
        XCTAssertEqual(backend.boots.count, 1)
        XCTAssertEqual(backend.boots.first?.appKey, "2987e04a5")
        XCTAssertEqual(backend.boots.first?.personalised, false, "Ohne iOS-Freigabe nur neutrale Werbung")
    }

    @MainActor
    func testGrantedInDialogMeansPersonalised() async {
        let backend = TallyShowcaseSDK()
        let att = FakeATT(dialogAnswer: .granted)
        let flow = makeFlow(backend: backend, att: att)
        await flow.ownershipChecked()
        await flow.introAccepted()
        await flow.bootTask?.value
        XCTAssertEqual(att.dialogs, 1)
        XCTAssertEqual(backend.boots.first?.personalised, true)
    }

    @MainActor
    func testAlreadyDecidedOnDeviceAsksNoSecondDialog() async {
        let backend = TallyShowcaseSDK()
        let att = FakeATT(state: .withheld)
        let flow = makeFlow(backend: backend, att: att)
        await flow.ownershipChecked()
        await flow.introAccepted()
        await flow.bootTask?.value
        XCTAssertEqual(att.dialogs, 0, "iOS hat schon entschieden: kein weiterer Dialog")
        XCTAssertEqual(backend.boots.first?.personalised, false)
    }

    @MainActor
    func testChangeInIOSSettingsReachesRunningSDK() async {
        let backend = TallyShowcaseSDK()
        let att = FakeATT(dialogAnswer: .withheld)
        let flow = makeFlow(backend: backend, att: att)
        await flow.ownershipChecked()
        await flow.introAccepted()
        await flow.bootTask?.value

        att.state = .granted          // Nutzer schaltet Tracking in den iOS-Einstellungen frei
        flow.resyncPermission()
        XCTAssertEqual(flow.permission, .granted)
        XCTAssertEqual(backend.privacyUpdates, [true])
        flow.resyncPermission()       // unverändert: kein weiteres Signal
        XCTAssertEqual(backend.privacyUpdates, [true])
        XCTAssertEqual(backend.boots.count, 1, "Kein zweiter SDK-Start")
    }

    @MainActor
    func testOwnerNeverStartsSDKNorDialog() async {
        let backend = TallyShowcaseSDK()
        let att = FakeATT()
        let defaults = Self.freshDefaults()
        defaults.set(true, forKey: ShowcaseCoordinator.introDefaultsKey)
        let flow = makeFlow(owner: true, backend: backend, defaults: defaults, att: att)
        await flow.ownershipChecked()
        XCTAssertEqual(flow.stage, .off)
        XCTAssertFalse(flow.offersControls)
        await flow.introAccepted()
        XCTAssertEqual(flow.stage, .off)
        XCTAssertTrue(backend.boots.isEmpty)
        XCTAssertEqual(att.dialogs, 0)
    }

    @MainActor
    func testPurchaseOrRestoreRemovesBannerAtOnce() async {
        let backend = TallyShowcaseSDK()
        let flow = makeFlow(backend: backend)
        await flow.ownershipChecked()
        await flow.introAccepted()
        await flow.bootTask?.value
        XCTAssertEqual(flow.stage, .live(bannerID: "q20mdbba1rgbik08"))

        flow.storeSignal(isPro: true)
        XCTAssertEqual(flow.stage, .off)
        XCTAssertFalse(flow.offersControls)
        XCTAssertEqual(backend.boots.count, 1)
    }

    @MainActor
    func testPurchaseDuringCheckCountsAsOwner() async {
        let backend = TallyShowcaseSDK()
        let flow = makeFlow(owner: false, backend: backend)
        flow.storeSignal(isPro: true)
        await flow.ownershipChecked()
        XCTAssertEqual(flow.stage, .off)
        XCTAssertTrue(backend.boots.isEmpty)
    }

    @MainActor
    func testNextLaunchAfterPurchaseSkipsSDK() async {
        let defaults = Self.freshDefaults()
        defaults.set(true, forKey: ShowcaseCoordinator.introDefaultsKey)
        let backend = TallyShowcaseSDK()
        let flow = makeFlow(owner: true, backend: backend, defaults: defaults)
        await flow.ownershipChecked()
        XCTAssertEqual(flow.stage, .off)
        XCTAssertTrue(backend.boots.isEmpty)
    }

    @MainActor
    func testIntroIsRememberedAcrossLaunches() async {
        let defaults = Self.freshDefaults()
        let att = FakeATT()
        let first = makeFlow(defaults: defaults, att: att)
        await first.ownershipChecked()
        await first.introAccepted()
        await first.bootTask?.value

        let backend = TallyShowcaseSDK()
        let second = makeFlow(backend: backend, defaults: defaults, att: att)
        XCTAssertTrue(second.introDone)
        await second.ownershipChecked()
        await second.bootTask?.value
        XCTAssertEqual(second.stage, .live(bannerID: "q20mdbba1rgbik08"), "Keine zweite Erklärung nach Neustart")
        XCTAssertEqual(backend.boots.count, 1)
        XCTAssertEqual(att.dialogs, 1, "iOS fragt insgesamt nur einmal")
    }

    @MainActor
    func testFailedBootHidesSlotWithoutRetryLoop() async {
        let backend = TallyShowcaseSDK()
        backend.bootResult = false
        let flow = makeFlow(backend: backend)
        await flow.ownershipChecked()
        await flow.introAccepted()
        await flow.bootTask?.value
        XCTAssertEqual(flow.stage, .off)
        flow.storeSignal(isPro: false)
        await flow.introAccepted()
        XCTAssertEqual(backend.boots.count, 1)
    }

    @MainActor
    func testAutomationShowsOnlyMockAndNeverBootsOrPrompts() async {
        let backend = TallyShowcaseSDK()
        let att = FakeATT()
        let flow = makeFlow(automated: true, mock: true, backend: backend, att: att)
        await flow.ownershipChecked()
        XCTAssertEqual(flow.stage, .intro)
        await flow.introAccepted()
        XCTAssertEqual(flow.stage, .mock)
        XCTAssertNil(flow.bootTask)
        XCTAssertTrue(backend.boots.isEmpty)
        XCTAssertEqual(att.dialogs, 0, "Unter Automation nie ATT")

        let plain = makeFlow(automated: true, mock: false, backend: backend)
        await plain.ownershipChecked()
        XCTAssertEqual(plain.stage, .off)
    }

    // MARK: 1.3 – iOS fragt beim ersten aktiven Start (App Review 19.12.2026, Guideline 2.1)

    @MainActor
    func testLaunchAsksIOSRightAwayBeforeAnySDKStartAndOnlyOnce() async {
        let backend = TallyShowcaseSDK()
        let att = FakeATT(dialogAnswer: .withheld)
        let defaults = Self.freshDefaults()
        let flow = makeFlow(backend: backend, defaults: defaults, att: att)
        await flow.ownershipChecked()
        await flow.greetOnForeground(sceneActive: true)
        await flow.bootTask?.value
        XCTAssertEqual(att.dialogs, 1, "Ohne Umweg über den Werbeplatz fragt iOS sofort")
        XCTAssertEqual(att.bootsSeenAtDialog, [0], "Der iOS-Dialog kommt vor jedem SDK-Start")
        XCTAssertEqual(flow.stage, .live(bannerID: "q20mdbba1rgbik08"))
        XCTAssertEqual(backend.boots.first?.personalised, false)
        XCTAssertTrue(defaults.bool(forKey: ShowcaseCoordinator.introDefaultsKey))

        // Rückkehr in die App: nichts Neues.
        await flow.greetOnForeground(sceneActive: true)
        await flow.bootTask?.value
        XCTAssertEqual(att.dialogs, 1)
        XCTAssertEqual(backend.boots.count, 1)
    }

    @MainActor
    func testLaunchWaitsForPurchaseCheckAndActiveScene() async {
        let att = FakeATT()
        let flow = makeFlow(att: att)
        await flow.greetOnForeground(sceneActive: true)
        XCTAssertEqual(att.dialogs, 0, "Vor der Kaufprüfung keine Frage")
        await flow.ownershipChecked()
        await flow.greetOnForeground(sceneActive: false)
        XCTAssertEqual(att.dialogs, 0, "Inaktiv zeigt iOS nichts, also auch kein Versuch")
        XCTAssertEqual(flow.stage, .intro)
        await flow.greetOnForeground(sceneActive: true)
        XCTAssertEqual(att.dialogs, 1)
    }

    @MainActor
    func testLaunchNeverAsksForProOrUnderAutomation() async {
        let att = FakeATT()
        let pro = makeFlow(owner: true, att: att)
        await pro.ownershipChecked()
        await pro.greetOnForeground(sceneActive: true)
        XCTAssertEqual(att.dialogs, 0)
        XCTAssertEqual(pro.stage, .off)

        let backend = TallyShowcaseSDK()
        let automated = makeFlow(automated: true, mock: true, backend: backend, att: att)
        await automated.ownershipChecked()
        await automated.greetOnForeground(sceneActive: true)
        XCTAssertEqual(att.dialogs, 0, "UI-Tests und Screenshots sehen nie einen Systemdialog")
        XCTAssertEqual(automated.stage, .intro, "UI-Tests finden weiter die Erklärung am Platz")
        XCTAssertTrue(backend.boots.isEmpty)
    }

    /// Bleibt iOS still (Stand danach weiter „noch nicht gefragt“), gilt nichts als erledigt:
    /// kein SDK, Erklärung bleibt, beim nächsten Aktivwerden wird erneut gefragt.
    @MainActor
    func testSilentSystemDialogStartsNothingAndAsksAgainNextTime() async {
        let backend = TallyShowcaseSDK()
        let att = FakeATT(dialogAnswer: .notAskedYet)
        let defaults = Self.freshDefaults()
        let flow = makeFlow(backend: backend, defaults: defaults, att: att)
        await flow.ownershipChecked()
        await flow.greetOnForeground(sceneActive: true)
        XCTAssertEqual(att.dialogs, 1)
        XCTAssertTrue(backend.boots.isEmpty, "Ohne iOS-Antwort kein SDK")
        XCTAssertEqual(flow.stage, .intro)
        XCTAssertFalse(flow.introDone)
        XCTAssertFalse(defaults.bool(forKey: ShowcaseCoordinator.introDefaultsKey))

        att.dialogAnswer = .granted
        await flow.greetOnForeground(sceneActive: true)
        await flow.bootTask?.value
        XCTAssertEqual(att.dialogs, 2)
        XCTAssertEqual(backend.boots.count, 1)
        XCTAssertEqual(backend.boots.first?.personalised, true)
    }

    /// Altnutzer aus 1.2: „Weiter“ gemerkt, iOS meldet aber weiter „noch nicht gefragt“.
    /// Das Merkzeichen gilt nicht; der Start-Dialog greift, und das SDK startet erst nach iOS.
    @MainActor
    func testLegacyIntroWithoutIOSAnswerIsResetAndAsksBeforeSDK() async {
        let backend = TallyShowcaseSDK()
        let att = FakeATT(state: .notAskedYet, dialogAnswer: .withheld)
        let defaults = Self.freshDefaults()
        defaults.set(true, forKey: ShowcaseCoordinator.introDefaultsKey)
        let flow = makeFlow(backend: backend, defaults: defaults, att: att)
        XCTAssertFalse(flow.introDone, "Gemerktes „Weiter“ ohne iOS-Antwort zählt nicht")
        XCTAssertFalse(defaults.bool(forKey: ShowcaseCoordinator.introDefaultsKey))
        await flow.ownershipChecked()
        XCTAssertEqual(flow.stage, .intro)
        XCTAssertNil(flow.bootTask, "Kein SDK-Start ohne iOS-Antwort")
        XCTAssertTrue(backend.boots.isEmpty)

        await flow.greetOnForeground(sceneActive: true)
        await flow.bootTask?.value
        XCTAssertEqual(att.dialogs, 1, "Der Start-Dialog greift auch für Altnutzer")
        XCTAssertEqual(att.bootsSeenAtDialog, [0])
        XCTAssertEqual(flow.stage, .live(bannerID: "q20mdbba1rgbik08"))
        XCTAssertTrue(defaults.bool(forKey: ShowcaseCoordinator.introDefaultsKey))
    }

    /// Altnutzer, bei dem iOS schon entschieden hat: Merkzeichen bleibt, kein neuer Dialog.
    @MainActor
    func testLegacyIntroWithIOSAnswerStaysDone() async {
        let backend = TallyShowcaseSDK()
        let att = FakeATT(state: .granted)
        let defaults = Self.freshDefaults()
        defaults.set(true, forKey: ShowcaseCoordinator.introDefaultsKey)
        let flow = makeFlow(backend: backend, defaults: defaults, att: att)
        XCTAssertTrue(flow.introDone)
        await flow.ownershipChecked()
        await flow.bootTask?.value
        XCTAssertEqual(att.dialogs, 0)
        XCTAssertEqual(backend.boots.first?.personalised, true)
    }

    /// Kauf, während der iOS-Dialog offen ist: Das SDK darf danach nicht mehr anlaufen.
    @MainActor
    func testPurchaseWhileDialogIsOpenKeepsSDKOff() async {
        let backend = TallyShowcaseSDK()
        let att = FakeATT(dialogAnswer: .granted)
        let flow = makeFlow(backend: backend, att: att)
        await flow.ownershipChecked()
        att.duringDialog = { flow.storeSignal(isPro: true) }
        await flow.greetOnForeground(sceneActive: true)
        await flow.bootTask?.value
        XCTAssertEqual(att.dialogs, 1)
        XCTAssertEqual(flow.stage, .off)
        XCTAssertTrue(backend.boots.isEmpty)
    }

    /// Schon auf dem Gerät entschieden (z. B. Tracking-Anfragen gesperrt): kein Dialog, Banner neutral.
    @MainActor
    func testLaunchWithDecidedDeviceSkipsDialogAndShowsNeutralBanner() async {
        let backend = TallyShowcaseSDK()
        let att = FakeATT(state: .withheld)
        let flow = makeFlow(backend: backend, att: att)
        await flow.ownershipChecked()
        await flow.greetOnForeground(sceneActive: true)
        await flow.bootTask?.value
        XCTAssertEqual(att.dialogs, 0)
        XCTAssertEqual(flow.stage, .live(bannerID: "q20mdbba1rgbik08"))
        XCTAssertEqual(backend.boots.first?.personalised, false)
    }

    /// Kaufstatus kommt allein aus der eigenen, lokalen Prüfung (Transaction.currentEntitlements),
    /// nicht aus dem Laden der Produkte: Ohne jedes StudioKit-Signal entscheidet sie den Platz.
    @MainActor
    func testLocalEntitlementCheckAloneDecidesWithoutStoreSignal() async {
        let att = FakeATT()
        let free = makeFlow(owner: false, att: att)
        await free.ownershipChecked()
        XCTAssertEqual(free.stage, .intro)
        let pro = makeFlow(owner: true, att: att)
        await pro.ownershipChecked()
        XCTAssertEqual(pro.stage, .off)
    }

    @MainActor
    func testMissingSetupOrSDKMeansAdFree() async {
        let noKeys = makeFlow(keys: nil)
        await noKeys.ownershipChecked()
        XCTAssertEqual(noKeys.stage, .off)
        XCTAssertFalse(noKeys.offersControls)

        let noSDK = makeFlow(backend: nil)
        await noSDK.ownershipChecked()
        XCTAssertEqual(noSDK.stage, .off)
    }
}
