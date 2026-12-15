import Foundation
import Testing
@testable import Fangbuch

// Werbung ab 1.2: Regel (rein) und Ablauf (mit Attrappe statt LevelPlay).

@MainActor
private final class RecordingAdSource: JettyAdSource {
    var bootResult = true
    private(set) var bootedKeys: [String] = []
    private(set) var bootedPersonal: [Bool] = []
    private(set) var consentUpdates: [Bool] = []

    func boot(appKey: String, personal: Bool) async -> Bool {
        bootedKeys.append(appKey)
        bootedPersonal.append(personal)
        return bootResult
    }

    func applyConsent(personal: Bool) {
        consentUpdates.append(personal)
    }
}

@MainActor
private final class PromptCounter {
    private(set) var count = 0
    func hit() { count += 1 }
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

    @Test func bootNeedsEveryCondition() {
        #expect(JettyBoardRules.mayBootSDK(purchasesVerified: true, isPro: false, automated: false,
                                           config: setup, consent: .neutral))
        #expect(JettyBoardRules.mayBootSDK(purchasesVerified: true, isPro: false, automated: false,
                                           config: setup, consent: .personal))
        #expect(!JettyBoardRules.mayBootSDK(purchasesVerified: false, isPro: false, automated: false,
                                            config: setup, consent: .neutral))
        #expect(!JettyBoardRules.mayBootSDK(purchasesVerified: true, isPro: true, automated: false,
                                            config: setup, consent: .neutral))
        #expect(!JettyBoardRules.mayBootSDK(purchasesVerified: true, isPro: false, automated: true,
                                            config: setup, consent: .neutral))
        #expect(!JettyBoardRules.mayBootSDK(purchasesVerified: true, isPro: false, automated: false,
                                            config: nil, consent: .neutral))
        #expect(!JettyBoardRules.mayBootSDK(purchasesVerified: true, isPro: false, automated: false,
                                            config: setup, consent: nil))
    }

    @Test func slotRule() {
        #expect(JettyBoardRules.reservesSlot(isPro: false, automated: false, canServe: true, dummy: false))
        #expect(!JettyBoardRules.reservesSlot(isPro: true, automated: false, canServe: true, dummy: false))
        #expect(!JettyBoardRules.reservesSlot(isPro: true, automated: true, canServe: false, dummy: true))
        #expect(!JettyBoardRules.reservesSlot(isPro: false, automated: true, canServe: true, dummy: false))
        #expect(!JettyBoardRules.reservesSlot(isPro: false, automated: false, canServe: false, dummy: false))
        #expect(JettyBoardRules.reservesSlot(isPro: false, automated: true, canServe: false, dummy: true))
    }

    @Test func trackingOnlyAfterYes() {
        #expect(JettyBoardRules.mayAskTracking(consent: .personal, automated: false, isPro: false))
        #expect(!JettyBoardRules.mayAskTracking(consent: .neutral, automated: false, isPro: false))
        #expect(!JettyBoardRules.mayAskTracking(consent: .personal, automated: true, isPro: false))
        #expect(!JettyBoardRules.mayAskTracking(consent: .personal, automated: false, isPro: true))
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
                        onTracking: @escaping @MainActor () async -> Void = {}) -> JettyBoardKeeper {
        JettyBoardKeeper(config: config ?? setup, automated: automated, store: store,
                         feed: source, requestTracking: onTracking)
    }

    @Test func nothingBeforePurchaseCheck() async {
        let source = RecordingAdSource()
        let board = keeper(source, store: freshStore())
        #expect(board.slot == .none)
        await board.answer(.neutral)
        #expect(source.bootedKeys.isEmpty)
        #expect(board.slot == .none)
    }

    @Test func freeUserGetsQuestionThenBanner() async {
        let source = RecordingAdSource()
        let board = keeper(source, store: freshStore())
        await board.purchasesVerified(isPro: false)
        #expect(board.slot == .question)
        #expect(source.bootedKeys.isEmpty)
        await board.answer(.neutral)
        #expect(source.bootedKeys == ["key1"])
        #expect(source.bootedPersonal == [false])
        #expect(board.slot == .live(unitID: "unit1"))
    }

    @Test func trackingPromptOnlyAfterYes() async {
        let prompts = PromptCounter()
        let source = RecordingAdSource()
        let board = keeper(source, store: freshStore(), onTracking: { prompts.hit() })
        await board.purchasesVerified(isPro: false)
        await board.answer(.neutral)
        #expect(prompts.count == 0)
        await board.answer(.personal)
        #expect(prompts.count == 1)
        // SDK läuft schon: nur die Einwilligung wird nachgereicht, kein zweiter Start.
        #expect(source.bootedKeys.count == 1)
        #expect(source.consentUpdates == [true])
    }

    @Test func proNeverBoots() async {
        let source = RecordingAdSource()
        let store = freshStore()
        store.set(JettyConsent.personal.rawValue, forKey: JettyBoardKeeper.consentKey)
        let prompts = PromptCounter()
        let board = keeper(source, store: store, onTracking: { prompts.hit() })
        await board.purchasesVerified(isPro: true)
        await board.answer(.personal)
        #expect(board.slot == .none)
        #expect(!board.offersConsentSetting)
        #expect(source.bootedKeys.isEmpty)
        #expect(prompts.count == 0)
    }

    @Test func purchaseOrRestoreClearsSlotAndNextLaunchStaysQuiet() async {
        let store = freshStore()
        let first = RecordingAdSource()
        let board = keeper(first, store: store)
        await board.purchasesVerified(isPro: false)
        await board.answer(.neutral)
        #expect(board.slot == .live(unitID: "unit1"))
        await board.proStatusChanged(true)
        #expect(board.slot == .none)
        #expect(!board.offersConsentSetting)

        // Nächster Start als Käufer: Antwort liegt gespeichert vor, trotzdem kein SDK-Start.
        let second = RecordingAdSource()
        let relaunch = keeper(second, store: store)
        await relaunch.purchasesVerified(isPro: true)
        #expect(relaunch.slot == .none)
        #expect(second.bootedKeys.isEmpty)
    }

    @Test func savedAnswerSkipsQuestion() async {
        let store = freshStore()
        store.set(JettyConsent.neutral.rawValue, forKey: JettyBoardKeeper.consentKey)
        let source = RecordingAdSource()
        let board = keeper(source, store: store)
        await board.purchasesVerified(isPro: false)
        #expect(board.slot == .live(unitID: "unit1"))
        #expect(source.bootedKeys == ["key1"])
    }

    @Test func failedBootHidesSlotWithoutRetryLoop() async {
        let source = RecordingAdSource()
        source.bootResult = false
        let board = keeper(source, store: freshStore())
        await board.purchasesVerified(isPro: false)
        await board.answer(.neutral)
        #expect(board.slot == .none)
        await board.proStatusChanged(false)
        await board.answer(.personal)
        #expect(source.bootedKeys.count == 1)
    }

    @Test func automationNeverShowsOrBoots() async {
        let source = RecordingAdSource()
        let board = keeper(source, store: freshStore(), automated: true)
        await board.purchasesVerified(isPro: false)
        await board.answer(.personal)
        #expect(board.slot == .none)
        #expect(source.bootedKeys.isEmpty)
    }

    @Test func missingSetupOrSdkMeansAdFree() async {
        let noSetup = keeper(RecordingAdSource(), store: freshStore(), config: .some(nil))
        await noSetup.purchasesVerified(isPro: false)
        #expect(noSetup.slot == .none)

        let noSdk = JettyBoardKeeper(config: setup, automated: false, store: freshStore(),
                                     feed: nil, requestTracking: {})
        await noSdk.purchasesVerified(isPro: false)
        #expect(noSdk.slot == .none)
        #expect(!noSdk.offersConsentSetting)
    }

    @Test func dummyModeShowsSpaceWithoutSdkButNotForPro() async {
        let free = JettyBoardKeeper(config: setup, automated: true, dummy: true, store: freshStore(),
                                    feed: nil, requestTracking: {})
        await free.purchasesVerified(isPro: false)
        #expect(free.slot == .question)
        await free.answer(.neutral)
        #expect(free.slot == .dummy)

        let pro = JettyBoardKeeper(config: setup, automated: true, dummy: true, forcedPro: true,
                                   store: freshStore(), feed: nil, requestTracking: {})
        await pro.purchasesVerified(isPro: false)
        #expect(pro.slot == .none)
    }

    @Test func liveFactoryInTestHostStaysQuiet() async {
        // Der Test-Host hat XCTestConfigurationFilePath → Automation → kein Platz, kein SDK.
        let live = JettyBoardKeeper.live()
        await live.purchasesVerified(isPro: false)
        #expect(live.slot == .none)
    }

    @Test func onlyAppKeyAndConsentReachTheSdk() async {
        // Fang-/Gewässer-/Standortdaten haben keinen Weg ins SDK: die Schnittstelle kennt nur diese zwei Werte.
        let source = RecordingAdSource()
        let board = keeper(source, store: freshStore())
        await board.purchasesVerified(isPro: false)
        await board.answer(.personal)
        #expect(source.bootedKeys == ["key1"])
        #expect(source.bootedPersonal == [true])
    }
}
