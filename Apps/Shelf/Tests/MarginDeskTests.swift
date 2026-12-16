import Foundation
import Testing
@testable import Shelf

/// Attrappe für das Werbe-SDK: zählt Starts und Personalisierungs-Wechsel.
@MainActor
final class RecordingMarginNetwork: MarginNetwork {
    private(set) var launches: [(appKey: String, personalized: Bool)] = []
    private(set) var personalizationChanges: [Bool] = []
    var launchSucceeds = true

    func launch(appKey: String, personalized: Bool, completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        launches.append((appKey, personalized))
        completion(launchSucceeds)
    }

    func applyPersonalization(_ personalized: Bool) {
        personalizationChanges.append(personalized)
    }
}

/// Simuliertes iOS: hält den ATT-Stand, zählt Dialoge und setzt nach dem Dialog die Antwort
/// (Klasse statt `var`, damit der Stand in Swift 6 in den Abschlüssen änderbar bleibt).
@MainActor
final class ShelfATTStub {
    var access: MarginIDAccess
    /// Was die Person im iOS-Dialog wählt.
    var dialogOutcome: MarginIDAccess
    private(set) var dialogs = 0

    init(_ access: MarginIDAccess = .unanswered, dialogOutcome: MarginIDAccess = .notShared) {
        self.access = access
        self.dialogOutcome = dialogOutcome
    }

    func showDialog() {
        dialogs += 1
        if access == .unanswered { access = dialogOutcome }
    }
}

@Suite("MarginPolicy")
struct MarginPolicyTests {
    private func situation(_ ownership: ProOwnership = .free, automation: Bool = false, placeholder: Bool = false,
                           configured: Bool = true, linked: Bool = true, turned: Bool = true,
                           sdk: MarginSDKState = .idle) -> MarginPolicy.Situation {
        .init(ownership: ownership, automation: automation, placeholder: placeholder,
              configured: configured, sdkLinked: linked, flyleafTurned: turned, sdk: sdk)
    }

    @Test func configNeedsProviderKeyAndUnit() {
        #expect(MarginConfig(provider: "levelplay", appKey: "k1", bannerUnit: "u1") != nil)
        #expect(MarginConfig(provider: " LevelPlay ", appKey: "k1", bannerUnit: "u1") != nil)
        #expect(MarginConfig(provider: "off", appKey: "k1", bannerUnit: "u1") == nil)
        #expect(MarginConfig(provider: nil, appKey: "k1", bannerUnit: "u1") == nil)
        #expect(MarginConfig(provider: "levelplay", appKey: " ", bannerUnit: "u1") == nil)
        #expect(MarginConfig(provider: "levelplay", appKey: "k1", bannerUnit: nil) == nil)
        #expect(MarginConfig(provider: "levelplay", appKey: 42, bannerUnit: "u1") == nil)
    }

    @Test func placeholdersAndBuildVariablesMeanAdFree() {
        #expect(MarginConfig(provider: "levelplay", appKey: "PLATZHALTER", bannerUnit: "u1") == nil)
        #expect(MarginConfig(provider: "levelplay", appKey: "$(SHELF_KEY)", bannerUnit: "u1") == nil)
        #expect(MarginConfig(provider: "levelplay", appKey: "k1", bannerUnit: "todo-later") == nil)
        #expect(MarginConfig(provider: "levelplay", appKey: "XXXXXXXX", bannerUnit: "u1") == nil)
    }

    @Test func shippedInfoPlistCarriesSetup() {
        #expect(MarginConfig(infoDictionary: Bundle.main.infoDictionary) != nil)
    }

    @Test func proOrUncheckedNeverGetsASlot() {
        for ownership in [ProOwnership.owner, .unchecked] {
            for sdk in [MarginSDKState.idle, .launching, .running] {
                #expect(MarginPolicy.decide(situation(ownership, sdk: sdk)) == .noSlot)
            }
            #expect(MarginPolicy.decide(situation(ownership, placeholder: true)) == .noSlot)
            #expect(!MarginPolicy.offersSettings(situation(ownership)))
        }
    }

    @Test func freeUserFlow() {
        #expect(MarginPolicy.decide(situation(turned: false)) == .flyleaf)
        #expect(MarginPolicy.decide(situation(sdk: .idle)) == .launchSDK)
        #expect(MarginPolicy.decide(situation(sdk: .launching)) == .waitForSDK)
        #expect(MarginPolicy.decide(situation(sdk: .running)) == .showBanner)
        #expect(MarginPolicy.decide(situation(sdk: .failed)) == .noSlot)
        #expect(MarginPolicy.offersSettings(situation()))
    }

    @Test func automationMissingSetupOrUnlinkedSDKStayAdFree() {
        #expect(MarginPolicy.decide(situation(automation: true)) == .noSlot)
        #expect(MarginPolicy.decide(situation(configured: false)) == .noSlot)
        #expect(MarginPolicy.decide(situation(linked: false)) == .noSlot)
        #expect(!MarginPolicy.offersSettings(situation(automation: true)))
    }

    @Test func uiTestPlaceholderNeverLaunches() {
        #expect(MarginPolicy.decide(situation(automation: true, placeholder: true, linked: false, turned: false)) == .flyleaf)
        #expect(MarginPolicy.decide(situation(automation: true, placeholder: true, linked: false)) == .placeholder)
        #expect(MarginPolicy.offersSettings(situation(automation: true, placeholder: true, linked: false)))
    }

    @Test func systemAskOnlyWhileIOSHasNotAsked() {
        #expect(MarginPolicy.wantsSystemAsk(.unanswered, automation: false, ownership: .free))
        #expect(!MarginPolicy.wantsSystemAsk(.shared, automation: false, ownership: .free))
        #expect(!MarginPolicy.wantsSystemAsk(.notShared, automation: false, ownership: .free))
    }

    @Test func systemAskNeverForProOrAutomation() {
        #expect(!MarginPolicy.wantsSystemAsk(.unanswered, automation: true, ownership: .free))
        #expect(!MarginPolicy.wantsSystemAsk(.unanswered, automation: false, ownership: .owner))
        #expect(!MarginPolicy.wantsSystemAsk(.unanswered, automation: false, ownership: .unchecked))
    }

    @Test func tailoredAdsOnlyWithIOSPermission() {
        #expect(MarginPolicy.tailored(.shared))
        #expect(!MarginPolicy.tailored(.notShared))
        #expect(!MarginPolicy.tailored(.unanswered))
    }
}

@Suite("MarginDesk")
@MainActor
struct MarginDeskTests {
    private let config = MarginConfig(provider: "levelplay", appKey: "key-7", bannerUnit: "unit-9")

    private func isolatedStore() -> UserDefaults {
        let name = "shelf.margin.tests.\(UUID().uuidString)"
        let store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        return store
    }

    private func desk(_ network: RecordingMarginNetwork?, store: UserDefaults, att: ShelfATTStub = ShelfATTStub(),
                      config: MarginConfig?? = nil, automation: Bool = false) -> MarginDesk {
        MarginDesk(config: config ?? self.config, automation: automation, placeholder: false,
                   store: store, network: network,
                   readIDAccess: { att.access },
                   requestTracking: { att.showDialog() })
    }

    @Test func nothingBeforePurchaseCheck() {
        let network = RecordingMarginNetwork()
        let store = isolatedStore()
        store.set(true, forKey: MarginDesk.flyleafKey)
        let sut = desk(network, store: store)
        sut.proStatusChanged(ownsPro: false)
        #expect(sut.decision == .noSlot)
        #expect(network.launches.isEmpty)
    }

    @Test func flyleafThenIOSDialogThenGenericBanner() async {
        let network = RecordingMarginNetwork()
        let att = ShelfATTStub(.unanswered, dialogOutcome: .notShared)
        let sut = desk(network, store: isolatedStore(), att: att)
        sut.purchasesVerified(ownsPro: false)
        #expect(sut.decision == .flyleaf)
        #expect(att.dialogs == 0, "Kein iOS-Dialog vor dem Vorsatzblatt")
        #expect(network.launches.isEmpty, "Vor „Weiter“ startet kein SDK")

        await sut.turnFlyleaf()
        #expect(att.dialogs == 1, "Nach „Weiter“ fragt immer iOS")
        #expect(sut.idAccess == .notShared)
        #expect(network.launches.count == 1)
        #expect(network.launches.first?.appKey == "key-7")
        #expect(network.launches.first?.personalized == false)
        #expect(sut.decision == .showBanner)
        #expect(sut.liveBannerUnit == "unit-9")
    }

    @Test func iosPermissionMakesAdsTailored() async {
        let network = RecordingMarginNetwork()
        let att = ShelfATTStub(.unanswered, dialogOutcome: .shared)
        let sut = desk(network, store: isolatedStore(), att: att)
        sut.purchasesVerified(ownsPro: false)
        await sut.turnFlyleaf()
        #expect(att.dialogs == 1)
        #expect(network.launches.first?.personalized == true)
    }

    @Test func iosAlreadyDecidedMeansNoSecondDialog() async {
        for decided in [MarginIDAccess.shared, .notShared] {
            let network = RecordingMarginNetwork()
            let att = ShelfATTStub(decided)
            let sut = desk(network, store: isolatedStore(), att: att)
            sut.purchasesVerified(ownsPro: false)
            await sut.turnFlyleaf()
            #expect(att.dialogs == 0)
            #expect(network.launches.first?.personalized == MarginPolicy.tailored(decided))
        }
    }

    @Test func changeInIOSSettingsReachesRunningSDKWithoutRelaunch() async {
        let network = RecordingMarginNetwork()
        let att = ShelfATTStub(.unanswered, dialogOutcome: .shared)
        let sut = desk(network, store: isolatedStore(), att: att)
        sut.purchasesVerified(ownsPro: false)
        await sut.turnFlyleaf()

        att.access = .notShared          // in den iOS-Einstellungen entzogen
        sut.syncIDAccess()
        #expect(sut.idAccess == .notShared)
        sut.syncIDAccess()               // unverändert: kein zweites Signal
        att.access = .shared
        sut.syncIDAccess()
        #expect(network.launches.count == 1)
        #expect(network.personalizationChanges == [false, true])
    }

    @Test func proOwnerNeverLaunchesOrIsAsked() async {
        let network = RecordingMarginNetwork()
        let att = ShelfATTStub()
        let sut = desk(network, store: isolatedStore(), att: att)
        sut.purchasesVerified(ownsPro: true)
        await sut.turnFlyleaf()
        #expect(network.launches.isEmpty)
        #expect(att.dialogs == 0)
        #expect(!sut.flyleafTurned)
        #expect(sut.decision == .noSlot)
        #expect(!sut.offersSettings)
    }

    @Test func purchaseOrRestoreRemovesBannerAndNextLaunchSkipsSDK() async {
        let network = RecordingMarginNetwork()
        let store = isolatedStore()
        let sut = desk(network, store: store)
        sut.purchasesVerified(ownsPro: false)
        await sut.turnFlyleaf()
        #expect(sut.decision == .showBanner)

        // Kauf oder „Käufe wiederherstellen“ in derselben Sitzung.
        sut.proStatusChanged(ownsPro: true)
        #expect(sut.decision == .noSlot)
        #expect(sut.liveBannerUnit == nil)

        // Nächster Start: Kaufprüfung ergibt Pro, das SDK wird nicht initialisiert.
        let nextNetwork = RecordingMarginNetwork()
        let next = desk(nextNetwork, store: store)
        next.purchasesVerified(ownsPro: true)
        #expect(nextNetwork.launches.isEmpty)
        #expect(next.decision == .noSlot)
    }

    @Test func turnedFlyleafSkipsItOnNextLaunch() {
        let store = isolatedStore()
        store.set(true, forKey: MarginDesk.flyleafKey)
        let network = RecordingMarginNetwork()
        let att = ShelfATTStub(.notShared)
        let sut = desk(network, store: store, att: att)
        sut.purchasesVerified(ownsPro: false)
        #expect(network.launches.count == 1)
        #expect(att.dialogs == 0)
        #expect(sut.decision == .showBanner)
    }

    @Test func automationOrMissingSetupNeverLaunchesOrAsks() async {
        let network = RecordingMarginNetwork()
        let att = ShelfATTStub()
        let automated = desk(network, store: isolatedStore(), att: att, automation: true)
        automated.purchasesVerified(ownsPro: false)
        await automated.turnFlyleaf()
        #expect(automated.decision == .noSlot)

        let unconfigured = desk(network, store: isolatedStore(), att: att, config: .some(nil))
        unconfigured.purchasesVerified(ownsPro: false)
        await unconfigured.turnFlyleaf()
        #expect(unconfigured.decision == .noSlot)

        let unlinked = desk(nil, store: isolatedStore(), att: att)
        unlinked.purchasesVerified(ownsPro: false)
        #expect(unlinked.decision == .noSlot)
        #expect(network.launches.isEmpty)
        #expect(att.dialogs == 0)
    }

    @Test func failedLaunchHidesSlotAndDoesNotRetry() async {
        let network = RecordingMarginNetwork()
        network.launchSucceeds = false
        let sut = desk(network, store: isolatedStore())
        sut.purchasesVerified(ownsPro: false)
        await sut.turnFlyleaf()
        #expect(sut.decision == .noSlot)
        sut.proStatusChanged(ownsPro: false)
        #expect(network.launches.count == 1)
    }

    @Test func liveDeskInTestHostStaysQuiet() async {
        // Der Unit-Test-Host zählt als Automation: kein SDK, kein Werbeplatz, kein iOS-Dialog.
        let live = MarginDesk.live()
        live.purchasesVerified(ownsPro: false)
        await live.turnFlyleaf()
        #expect(live.decision == .noSlot)
        #expect(live.idAccess == .unanswered)
    }
}
