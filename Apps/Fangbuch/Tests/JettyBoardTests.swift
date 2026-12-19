import Foundation
import Testing
@testable import Fangbuch

// Werbung ab 1.2: Regel (rein) und Ablauf (mit Attrappe statt LevelPlay).

@MainActor
private final class RecordingAdSource: JettyAdSource {
    var startResult = true
    private(set) var startedKeys: [String] = []
    private(set) var startedMatched: [Bool] = []
    private(set) var signalUpdates: [Bool] = []

    func start(key: String, matched: Bool) async -> Bool {
        startedKeys.append(key)
        startedMatched.append(matched)
        return startResult
    }

    func updateSignals(matched: Bool) {
        signalUpdates.append(matched)
    }
}

/// Spielt iOS: aktueller ATT-Stand und die Antwort, die der Dialog liefern würde.
@MainActor
private final class FakeTracking {
    var answer: JettyTrackingAnswer
    /// Antwort des Dialogs; `.open` spielt „iOS hat den Dialog still nicht gezeigt“.
    var reply: JettyTrackingAnswer
    private(set) var asked = 0

    init(start: JettyTrackingAnswer = .open, reply: JettyTrackingAnswer = .declined) {
        self.answer = start
        self.reply = reply
    }

    func ask() {
        asked += 1
        if answer == .open { answer = reply }
    }
}

@Suite("JettyBoardRules")
struct JettyBoardRulesTests {
    private let setup = JettyBoardSetup(provider: "levelplay", appKey: "key1", unitID: "unit1")

    @Test func setupNeedsProviderKeyAndUnit() {
        #expect(JettyBoardSetup(provider: "levelplay", appKey: "k", unitID: "u") != nil)
        #expect(JettyBoardSetup(provider: " LevelPlay ", appKey: "k", unitID: "u") != nil)
        #expect(JettyBoardSetup(provider: "off", appKey: "k", unitID: "u") == nil)
        #expect(JettyBoardSetup(provider: "admob", appKey: "k", unitID: "u") == nil)
        #expect(JettyBoardSetup(provider: nil, appKey: "k", unitID: "u") == nil)
        #expect(JettyBoardSetup(provider: "levelplay", appKey: "  ", unitID: "u") == nil)
        #expect(JettyBoardSetup(provider: "levelplay", appKey: "k", unitID: nil) == nil)
    }

    @Test func placeholdersAndBuildVariablesMeanAdFree() {
        #expect(JettyBoardSetup(provider: "levelplay", appKey: "PLATZHALTER", unitID: "u") == nil)
        #expect(JettyBoardSetup(provider: "levelplay", appKey: "$(FB_ADS_KEY)", unitID: "u") == nil)
        #expect(JettyBoardSetup(provider: "levelplay", appKey: "k", unitID: "todo-later") == nil)
        #expect(JettyBoardSetup(provider: "levelplay", appKey: "k", unitID: "placeholder") == nil)
    }

    @Test func shippedInfoPlistCarriesTheSetup() {
        let shipped = JettyBoardSetup(infoPlist: Bundle.main.infoDictionary)
        #expect(shipped?.appKey == "2987eb13d")
        #expect(shipped?.unitID == "hh696cja2ktcxnwx")
    }

    @Test func networkWakesOnlyWhenEverythingHolds() {
        #expect(JettyBoardRules.canWakeNetwork(storeChecked: true, paid: false, underTest: false,
                                               setup: setup, noticeSeen: true, iosAnswered: true))
        #expect(!JettyBoardRules.canWakeNetwork(storeChecked: false, paid: false, underTest: false,
                                                setup: setup, noticeSeen: true, iosAnswered: true))
        #expect(!JettyBoardRules.canWakeNetwork(storeChecked: true, paid: true, underTest: false,
                                                setup: setup, noticeSeen: true, iosAnswered: true))
        #expect(!JettyBoardRules.canWakeNetwork(storeChecked: true, paid: false, underTest: true,
                                                setup: setup, noticeSeen: true, iosAnswered: true))
        #expect(!JettyBoardRules.canWakeNetwork(storeChecked: true, paid: false, underTest: false,
                                                setup: nil, noticeSeen: true, iosAnswered: true))
        #expect(!JettyBoardRules.canWakeNetwork(storeChecked: true, paid: false, underTest: false,
                                                setup: setup, noticeSeen: false, iosAnswered: true))
        // Ab 1.3: ohne iOS-Antwort auf die Tracking-Frage startet kein SDK.
        #expect(!JettyBoardRules.canWakeNetwork(storeChecked: true, paid: false, underTest: false,
                                                setup: setup, noticeSeen: true, iosAnswered: false))
    }

    @Test func slotRule() {
        #expect(JettyBoardRules.holdsSlot(paid: false, underTest: false, servable: true, dummy: false))
        #expect(!JettyBoardRules.holdsSlot(paid: true, underTest: false, servable: true, dummy: false))
        #expect(!JettyBoardRules.holdsSlot(paid: true, underTest: true, servable: false, dummy: true))
        #expect(!JettyBoardRules.holdsSlot(paid: false, underTest: true, servable: true, dummy: false))
        #expect(!JettyBoardRules.holdsSlot(paid: false, underTest: false, servable: false, dummy: false))
        #expect(JettyBoardRules.holdsSlot(paid: false, underTest: true, servable: false, dummy: true))
    }

    @Test func systemDialogWheneverIOSHasNotAskedYet() {
        #expect(JettyBoardRules.showsSystemDialog(for: .open, underTest: false, paid: false))
        #expect(!JettyBoardRules.showsSystemDialog(for: .allowed, underTest: false, paid: false))
        #expect(!JettyBoardRules.showsSystemDialog(for: .declined, underTest: false, paid: false))
        #expect(!JettyBoardRules.showsSystemDialog(for: .open, underTest: true, paid: false))
        #expect(!JettyBoardRules.showsSystemDialog(for: .open, underTest: false, paid: true))
    }

    @Test func matchedAdsOnlyWhenIOSAllows() {
        #expect(JettyBoardRules.matchedAds(.allowed))
        #expect(!JettyBoardRules.matchedAds(.declined))
        #expect(!JettyBoardRules.matchedAds(.open))
    }

    @Test func automationFlagsAreRecognised() {
        #expect(JettyBoardRules.isAutomated(arguments: ["app", "-uitest"], environment: [:]))
        #expect(JettyBoardRules.isAutomated(arguments: ["app", "-uiScreenshots"], environment: [:]))
        #expect(JettyBoardRules.isAutomated(arguments: ["app"],
                                            environment: ["XCTestConfigurationFilePath": "/x"]))
        #expect(!JettyBoardRules.isAutomated(arguments: ["app"], environment: [:]))
        // Test-Schalter wirken nur zusammen mit -uitest, nie in einer normalen App.
        #expect(!JettyBoardRules.wantsDummy(arguments: ["app", "-fbJettyDummy"]))
        #expect(JettyBoardRules.wantsDummy(arguments: ["app", "-uitest", "-fbJettyDummy"]))
        #expect(!JettyBoardRules.forcesPro(arguments: ["app", "-fbProUnlocked"]))
        #expect(JettyBoardRules.forcesPro(arguments: ["app", "-uitest", "-fbProUnlocked"]))
    }
}

@Suite("JettyBoardKeeper")
@MainActor
struct JettyBoardKeeperTests {
    private let setup = JettyBoardSetup(provider: "levelplay", appKey: "key1", unitID: "unit1")

    private func freshStore() -> UserDefaults {
        let name = "fangbuch.jetty.tests.\(UUID().uuidString)"
        let store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        return store
    }

    private func keeper(_ source: RecordingAdSource?, store: UserDefaults,
                        config: JettyBoardSetup?? = .none, automated: Bool = false,
                        ios given: FakeTracking? = nil) -> JettyBoardKeeper {
        let ios = given ?? FakeTracking()
        return JettyBoardKeeper(config: config ?? setup, automated: automated, store: store,
                         feed: source,
                         readTracking: { ios.answer },
                         requestTracking: { ios.ask() })
    }

    @Test func nothingBeforePurchaseCheck() async {
        let source = RecordingAdSource()
        let board = keeper(source, store: freshStore())
        #expect(board.slot == .none)
        await board.continueFromNotice()
        #expect(source.startedKeys.isEmpty)
        #expect(board.slot == .none)
        #expect(!board.noticeSeen)
    }

    @Test func noticeThenSystemDialogThenBanner() async {
        let ios = FakeTracking(reply: .declined)
        let source = RecordingAdSource()
        let board = keeper(source, store: freshStore(), ios: ios)
        await board.purchasesVerified(isPro: false)
        #expect(board.slot == .notice)
        #expect(source.startedKeys.isEmpty)
        #expect(ios.asked == 0)
        await board.continueFromNotice()
        // Nach „Weiter“ fragt immer iOS — Fangbuch selbst bietet keine Wahl.
        #expect(ios.asked == 1)
        #expect(source.startedKeys == ["key1"])
        #expect(source.startedMatched == [false])
        #expect(board.slot == .live(unitID: "unit1"))
    }

    @Test func matchedAdsOnlyAfterIOSAllows() async {
        let ios = FakeTracking(reply: .allowed)
        let source = RecordingAdSource()
        let board = keeper(source, store: freshStore(), ios: ios)
        await board.purchasesVerified(isPro: false)
        await board.continueFromNotice()
        #expect(ios.asked == 1)
        #expect(source.startedMatched == [true])
        #expect(board.tracking == .allowed)
    }

    @Test func noSecondDialogWhenIOSAlreadyDecided() async {
        let ios = FakeTracking(start: .declined)
        let source = RecordingAdSource()
        let board = keeper(source, store: freshStore(), ios: ios)
        await board.purchasesVerified(isPro: false)
        await board.continueFromNotice()
        #expect(ios.asked == 0)
        #expect(source.startedMatched == [false])
    }

    @Test func changeInIOSSettingsReachesRunningSdk() async {
        let ios = FakeTracking(reply: .declined)
        let source = RecordingAdSource()
        let board = keeper(source, store: freshStore(), ios: ios)
        await board.purchasesVerified(isPro: false)
        await board.continueFromNotice()
        ios.answer = .allowed
        board.appBecameActive()
        #expect(board.tracking == .allowed)
        #expect(source.signalUpdates == [true])
        #expect(source.startedKeys.count == 1)
        board.appBecameActive()
        #expect(source.signalUpdates == [true])
    }

    @Test func proNeverBoots() async {
        let ios = FakeTracking(reply: .allowed)
        let source = RecordingAdSource()
        let store = freshStore()
        store.set(true, forKey: JettyBoardKeeper.noticeKey)
        let board = keeper(source, store: store, ios: ios)
        await board.purchasesVerified(isPro: true)
        await board.continueFromNotice()
        #expect(board.slot == .none)
        #expect(!board.offersAdSettings)
        #expect(source.startedKeys.isEmpty)
        #expect(ios.asked == 0)
    }

    @Test func purchaseOrRestoreClearsSlotAndNextLaunchStaysQuiet() async {
        let store = freshStore()
        let first = RecordingAdSource()
        let board = keeper(first, store: store)
        await board.purchasesVerified(isPro: false)
        await board.continueFromNotice()
        #expect(board.slot == .live(unitID: "unit1"))
        await board.proStatusChanged(true)
        #expect(board.slot == .none)
        #expect(!board.offersAdSettings)

        // Nächster Start als Käufer: Hinweis war gesehen, trotzdem kein SDK-Start.
        let second = RecordingAdSource()
        let relaunch = keeper(second, store: store)
        await relaunch.purchasesVerified(isPro: true)
        #expect(relaunch.slot == .none)
        #expect(second.startedKeys.isEmpty)
    }

    @Test func seenNoticeSkipsStrip() async {
        let store = freshStore()
        store.set(true, forKey: JettyBoardKeeper.noticeKey)
        let source = RecordingAdSource()
        let board = keeper(source, store: store, ios: FakeTracking(start: .declined))
        await board.purchasesVerified(isPro: false)
        #expect(board.slot == .live(unitID: "unit1"))
        #expect(source.startedKeys == ["key1"])
    }

    @Test func failedBootHidesSlotWithoutRetryLoop() async {
        let source = RecordingAdSource()
        source.startResult = false
        let board = keeper(source, store: freshStore())
        await board.purchasesVerified(isPro: false)
        await board.continueFromNotice()
        #expect(board.slot == .none)
        await board.proStatusChanged(false)
        await board.continueFromNotice()
        #expect(source.startedKeys.count == 1)
    }

    @Test func automationNeverShowsOrBoots() async {
        let ios = FakeTracking(reply: .allowed)
        let source = RecordingAdSource()
        let board = keeper(source, store: freshStore(), automated: true, ios: ios)
        await board.purchasesVerified(isPro: false)
        await board.continueFromNotice()
        #expect(board.slot == .none)
        #expect(source.startedKeys.isEmpty)
        #expect(ios.asked == 0)
    }

    @Test func missingSetupOrSdkMeansAdFree() async {
        let noSetup = keeper(RecordingAdSource(), store: freshStore(), config: .some(nil))
        await noSetup.purchasesVerified(isPro: false)
        #expect(noSetup.slot == .none)

        let noSdk = keeper(nil, store: freshStore())
        await noSdk.purchasesVerified(isPro: false)
        #expect(noSdk.slot == .none)
        #expect(!noSdk.offersAdSettings)
    }

    @Test func dummyModeShowsSpaceWithoutSdkOrDialogButNotForPro() async {
        let ios = FakeTracking(reply: .allowed)
        let free = JettyBoardKeeper(config: setup, automated: true, dummy: true, store: freshStore(),
                                    feed: nil, readTracking: { ios.answer }, requestTracking: { ios.ask() })
        await free.purchasesVerified(isPro: false)
        #expect(free.slot == .notice)
        await free.continueFromNotice()
        #expect(free.slot == .dummy)
        #expect(ios.asked == 0)

        let pro = JettyBoardKeeper(config: setup, automated: true, dummy: true, forcedPro: true,
                                   store: freshStore(), feed: nil,
                                   readTracking: { .open }, requestTracking: {})
        await pro.purchasesVerified(isPro: false)
        #expect(pro.slot == .none)
    }

    @Test func liveFactoryInTestHostStaysQuiet() async {
        // Der Test-Host hat XCTestConfigurationFilePath → Automation → kein Platz, kein SDK.
        let live = JettyBoardKeeper.live()
        await live.purchasesVerified(isPro: false)
        #expect(live.slot == .none)
    }

    // MARK: 1.3 — iOS fragt beim Start (App Review 19.12.2026, Guideline 2.1)

    @Test func launchPromptAsksIOSBeforeAnySdkStartAndOnlyOnce() async {
        let ios = FakeTracking(reply: .declined)
        let source = RecordingAdSource()
        let board = keeper(source, store: freshStore(), ios: ios)
        await board.purchasesVerified(isPro: false)
        #expect(source.startedKeys.isEmpty, "Vor der iOS-Antwort darf das SDK nicht laufen.")
        await board.promptAtLaunch(sceneActive: true)
        #expect(ios.asked == 1)
        #expect(source.startedKeys == ["key1"])
        #expect(source.startedMatched == [false])
        #expect(board.slot == .live(unitID: "unit1"))
        // Rückkehr in die App: Antwort steht fest, kein zweiter Dialog, kein zweiter Start.
        await board.promptAtLaunch(sceneActive: true)
        #expect(ios.asked == 1)
        #expect(source.startedKeys.count == 1)
    }

    @Test func launchPromptAllowedGivesMatchedAds() async {
        let ios = FakeTracking(reply: .allowed)
        let source = RecordingAdSource()
        let board = keeper(source, store: freshStore(), ios: ios)
        await board.purchasesVerified(isPro: false)
        await board.promptAtLaunch(sceneActive: true)
        #expect(source.startedMatched == [true])
    }

    @Test func launchPromptStaysQuietWhenInactiveProOrAutomated() async {
        let ios = FakeTracking(reply: .allowed)
        let inactive = keeper(RecordingAdSource(), store: freshStore(), ios: ios)
        await inactive.purchasesVerified(isPro: false)
        await inactive.promptAtLaunch(sceneActive: false)
        #expect(ios.asked == 0)
        #expect(inactive.slot == .notice)

        let paid = keeper(RecordingAdSource(), store: freshStore(), ios: ios)
        await paid.purchasesVerified(isPro: true)
        await paid.promptAtLaunch(sceneActive: true)
        #expect(ios.asked == 0)

        let before = keeper(RecordingAdSource(), store: freshStore(), ios: ios)
        await before.promptAtLaunch(sceneActive: true)
        #expect(ios.asked == 0, "Ohne Kaufprüfung keine Frage.")

        let ui = keeper(RecordingAdSource(), store: freshStore(), automated: true, ios: ios)
        await ui.purchasesVerified(isPro: false)
        await ui.promptAtLaunch(sceneActive: true)
        #expect(ios.asked == 0)

        let shots = JettyBoardKeeper(config: setup, automated: true, dummy: true, store: freshStore(),
                                     feed: nil, readTracking: { ios.answer }, requestTracking: { ios.ask() })
        await shots.purchasesVerified(isPro: false)
        await shots.promptAtLaunch(sceneActive: true)
        #expect(ios.asked == 0)
        #expect(shots.slot == .notice)
    }

    @Test func silentDialogLeavesNothingDoneAndAsksAgain() async {
        let ios = FakeTracking(reply: .open)
        let source = RecordingAdSource()
        let store = freshStore()
        let board = keeper(source, store: store, ios: ios)
        await board.purchasesVerified(isPro: false)
        await board.promptAtLaunch(sceneActive: true)
        #expect(ios.asked == 1)
        #expect(source.startedKeys.isEmpty, "Ohne iOS-Antwort startet kein SDK.")
        #expect(board.slot == .notice)
        #expect(!board.noticeSeen)
        #expect(store.bool(forKey: JettyBoardKeeper.noticeKey) == false)
        // Nächstes Aktivwerden: iOS zeigt den Dialog jetzt.
        ios.reply = .declined
        await board.promptAtLaunch(sceneActive: true)
        #expect(ios.asked == 2)
        #expect(source.startedMatched == [false])
        #expect(store.bool(forKey: JettyBoardKeeper.noticeKey))
    }

    @Test func silentDialogAfterNoticeButtonAlsoKeepsSdkAsleep() async {
        let ios = FakeTracking(reply: .open)
        let source = RecordingAdSource()
        let board = keeper(source, store: freshStore(), ios: ios)
        await board.purchasesVerified(isPro: false)
        await board.continueFromNotice()
        #expect(ios.asked == 1)
        #expect(source.startedKeys.isEmpty)
        #expect(board.slot == .notice)
    }

    @Test func updateFromOneTwoWithoutIOSAnswerAsksBeforeBanner() async {
        // Unter 1.2 „Weiter“ getippt, iOS hat aber nie gefragt: kein Banner ohne Antwort.
        let store = freshStore()
        store.set(true, forKey: JettyBoardKeeper.noticeKey)
        let ios = FakeTracking(reply: .allowed)
        let source = RecordingAdSource()
        let board = keeper(source, store: store, ios: ios)
        await board.purchasesVerified(isPro: false)
        #expect(source.startedKeys.isEmpty)
        #expect(board.slot == .notice)
        await board.promptAtLaunch(sceneActive: true)
        #expect(ios.asked == 1)
        #expect(source.startedMatched == [true])
    }

    @Test func localPurchaseCheckAnswersWithoutProducts() async {
        // Kaufstatus kommt aus Transaction.currentEntitlements, nicht aus Product.products:
        // im Test-Host ohne StoreKit-Konfiguration gibt es keine Berechtigung, und die Prüfung endet.
        let owned = await CatchLogPurchaseCheck.holdsPro(productIDs: ["fangbuch.test.none"])
        #expect(!owned)
    }

    @Test func onlyAppKeyAndMatchedFlagReachTheSdk() async {
        // Fang-/Gewässer-/Standortdaten haben keinen Weg ins SDK: die Schnittstelle kennt nur diese zwei Werte.
        let source = RecordingAdSource()
        let board = keeper(source, store: freshStore(), ios: FakeTracking(reply: .allowed))
        await board.purchasesVerified(isPro: false)
        await board.continueFromNotice()
        #expect(source.startedKeys == ["key1"])
        #expect(source.startedMatched == [true])
    }
}
