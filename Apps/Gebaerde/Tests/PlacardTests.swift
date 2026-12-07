import XCTest
@testable import Fingra

/// Attrappe statt LevelPlay: zählt Starts und merkt sich das Einwilligungs-Signal.
@MainActor
private final class FakeService: PlacardService {
    var starts = 0
    var lastTailored: Bool?
    var succeeds = true

    func boot(key appKey: String, personalized tailored: Bool, finished done: @escaping @MainActor (Bool) -> Void) {
        starts += 1
        lastTailored = tailored
        done(succeeds)
    }

    func pushAdPersonalization(_ tailored: Bool) {
        lastTailored = tailored
    }
}

@MainActor
final class PlacardTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        executionTimeAllowance = 60
        defaults = UserDefaults(suiteName: "fingra.placard.unit")
        defaults.removePersistentDomain(forName: "fingra.placard.unit")
    }

    private let setup = PlacardSetup(vendor: "levelplay", appKey: "2a4ebfd9d", bannerUnit: "z07rfn34u0jzru8d")
    private let realRun = PlacardRun(arguments: [], environment: [:])

    private func board(service: PlacardService?, tracking: AdConsentGrant = .undetermined,
                       asked: (() -> Void)? = nil, run: PlacardRun? = nil) -> PlacardBoard {
        PlacardBoard(setup: setup, run: run ?? realRun, store: defaults, service: service,
                     requestTracking: { asked?() }, trackingStatus: { tracking })
    }

    func testSetupRejectsOffEmptyAndPlaceholders() {
        XCTAssertNotNil(setup)
        XCTAssertNil(PlacardSetup(vendor: "off", appKey: "abc", bannerUnit: "def"))
        XCTAssertNil(PlacardSetup(vendor: "levelplay", appKey: "", bannerUnit: "def"))
        XCTAssertNil(PlacardSetup(vendor: "levelplay", appKey: "$(LP_KEY)", bannerUnit: "def"))
        XCTAssertNil(PlacardSetup(vendor: "levelplay", appKey: "PLACEHOLDER", bannerUnit: "def"))
        XCTAssertNil(PlacardSetup(info: nil))
    }

    func testTestFlagsOnlyWorkInAutomation() {
        let plain = PlacardRun(arguments: ["-fingraAdSlot", "-fingraProPreview"], environment: [:])
        XCTAssertFalse(plain.automated)
        XCTAssertFalse(plain.showsDummy)
        XCTAssertFalse(plain.previewsPro)
        let ui = PlacardRun(arguments: ["-fingraUITest", "-fingraAdSlot"], environment: [:])
        XCTAssertTrue(ui.automated)
        XCTAssertTrue(ui.showsDummy)
        let shots = PlacardRun(arguments: ["-fingraScreenshots", "-fingraAdSlot"], environment: [:])
        XCTAssertFalse(shots.showsDummy, "Store-Screenshots zeigen nie einen Werbeplatz")
    }

    func testNothingBeforeOwnershipCheck() {
        let service = FakeService()
        let b = board(service: service)
        XCTAssertEqual(b.phase, .hidden)
        XCTAssertFalse(b.offersPreference)
        XCTAssertEqual(service.starts, 0)
    }

    func testFreeUserGetsInfoCardThenBanner() async {
        let service = FakeService()
        let b = board(service: service)
        b.purchasesVerified(hasPro: false)
        XCTAssertEqual(b.phase, .informing)
        XCTAssertEqual(service.starts, 0, "SDK startet erst nach „Weiter“")
        await b.proceed()
        XCTAssertEqual(service.starts, 1)
        XCTAssertEqual(service.lastTailored, false)
        XCTAssertEqual(b.phase, .showing(unit: "z07rfn34u0jzru8d"))
    }

    func testContinueAlwaysTriggersSystemPrompt() async {
        var asked = 0
        let b = board(service: FakeService(), asked: { asked += 1 })
        b.purchasesVerified(hasPro: false)
        await b.proceed()
        XCTAssertEqual(asked, 1, "„Weiter“ löst immer die iOS-Abfrage aus, keine eigene Vorfrage")
    }

    func testTailoredOnlyWhenAuthorized() async {
        for state in [AdConsentGrant.denied, .restricted, .undetermined] {
            defaults.removePersistentDomain(forName: "fingra.placard.unit")
            let service = FakeService()
            let b = board(service: service, tracking: state)
            b.purchasesVerified(hasPro: false)
            await b.proceed()
            XCTAssertEqual(service.lastTailored, false, "ohne ATT .authorized nie personalisiert (\(state))")
        }
        defaults.removePersistentDomain(forName: "fingra.placard.unit")
        let allowed = FakeService()
        let b = board(service: allowed, tracking: .authorized)
        b.purchasesVerified(hasPro: false)
        await b.proceed()
        XCTAssertEqual(allowed.lastTailored, true)
        XCTAssertEqual(b.tracking, .authorized, "Einstellungen zeigen den echten ATT-Status")
    }

    func testRefreshFollowsIosSettings() async {
        var state = AdConsentGrant.authorized
        let service = FakeService()
        let b = PlacardBoard(setup: setup, run: realRun, store: defaults, service: service,
                             requestTracking: {}, trackingStatus: { state })
        b.purchasesVerified(hasPro: false)
        await b.proceed()
        XCTAssertEqual(service.lastTailored, true)
        state = .denied
        b.resyncConsentGrant()
        XCTAssertEqual(b.tracking, .denied)
        XCTAssertEqual(service.lastTailored, false, "Widerruf in iOS geht sofort ans SDK")
    }

    func testSettingsAskOnlyWhileUndetermined() async {
        var asked = 0
        let denied = board(service: FakeService(), tracking: .denied, asked: { asked += 1 })
        denied.purchasesVerified(hasPro: false)
        await denied.askTracking()
        XCTAssertEqual(asked, 0, "abgelehnt: kein Prompt, nur Link zu den iOS-Einstellungen")
        let open = board(service: FakeService(), tracking: .undetermined, asked: { asked += 1 })
        open.purchasesVerified(hasPro: false)
        await open.askTracking()
        XCTAssertEqual(asked, 1)
    }

    func testProNeverStartsAndPurchaseHidesSpace() async {
        let service = FakeService()
        let pro = board(service: service)
        pro.purchasesVerified(hasPro: true)
        XCTAssertEqual(pro.phase, .hidden)
        await pro.proceed()
        XCTAssertEqual(service.starts, 0, "Pro startet das SDK nie")

        defaults.removePersistentDomain(forName: "fingra.placard.unit")
        let free = board(service: FakeService())
        free.purchasesVerified(hasPro: false)
        await free.proceed()
        free.tierMoved(toPro: true)
        XCTAssertEqual(free.phase, .hidden, "Kauf blendet den Platz sofort aus")
        XCTAssertFalse(free.offersPreference)
    }

    func testStoredNoticeSkipsInfoCard() async {
        let first = board(service: FakeService())
        first.purchasesVerified(hasPro: false)
        await first.proceed()
        let second = board(service: FakeService())
        second.purchasesVerified(hasPro: false)
        XCTAssertNotEqual(second.phase, .informing)
    }

    func testFailedStartDoesNotLoop() async {
        let service = FakeService()
        service.succeeds = false
        let b = board(service: service)
        b.purchasesVerified(hasPro: false)
        await b.proceed()
        b.tierMoved(toPro: false)
        XCTAssertEqual(service.starts, 1)
        XCTAssertEqual(b.phase, .hidden)
    }

    func testBuildWithoutSdkShowsNothing() {
        let b = board(service: nil)
        b.purchasesVerified(hasPro: false)
        XCTAssertEqual(b.phase, .hidden)
        XCTAssertFalse(b.offersPreference)
    }

    func testAutomationNeverStartsSdk() async {
        let service = FakeService()
        let b = board(service: service, run: PlacardRun(arguments: ["-fingraUITest"], environment: [:]))
        b.purchasesVerified(hasPro: false)
        XCTAssertEqual(b.phase, .hidden)
        await b.proceed()
        XCTAssertEqual(service.starts, 0)
    }
}
