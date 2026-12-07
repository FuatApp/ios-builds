import XCTest
@testable import Fingra

/// Attrappe statt LevelPlay: zählt Starts und merkt sich das Einwilligungs-Signal.
@MainActor
private final class FakeService: PlacardService {
    var starts = 0
    var lastTailored: Bool?
    var succeeds = true

    func start(appKey: String, tailored: Bool, done: @escaping @MainActor (Bool) -> Void) {
        starts += 1
        lastTailored = tailored
        done(succeeds)
    }

    func updateConsent(tailored: Bool) {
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

    private func board(service: PlacardService?, authorized: Bool = false,
                       asked: (() -> Void)? = nil, run: PlacardRun? = nil) -> PlacardBoard {
        PlacardBoard(setup: setup, run: run ?? realRun, store: defaults, service: service,
                     requestTracking: { asked?() }, trackingAuthorized: { authorized })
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

    func testFreeUserGetsQuestionThenBanner() async {
        let service = FakeService()
        let b = board(service: service)
        b.ownershipChecked(pro: false)
        XCTAssertEqual(b.phase, .asking)
        XCTAssertEqual(service.starts, 0, "SDK startet erst nach der Antwort")
        await b.answer(.plain)
        XCTAssertEqual(service.starts, 1)
        XCTAssertEqual(service.lastTailored, false)
        XCTAssertEqual(b.phase, .showing(unit: "z07rfn34u0jzru8d"))
    }

    func testTailoredNeedsAttAuthorization() async {
        var asked = 0
        let denied = FakeService()
        let b1 = board(service: denied, authorized: false, asked: { asked += 1 })
        b1.ownershipChecked(pro: false)
        await b1.answer(.tailored)
        XCTAssertEqual(asked, 1, "ATT nur nach „passend“")
        XCTAssertEqual(denied.lastTailored, false, "ohne ATT-Erlaubnis nie personalisiert")

        defaults.removePersistentDomain(forName: "fingra.placard.unit")
        let allowed = FakeService()
        let b2 = board(service: allowed, authorized: true)
        b2.ownershipChecked(pro: false)
        await b2.answer(.tailored)
        XCTAssertEqual(allowed.lastTailored, true)
    }

    func testPlainAnswerNeverAsksForTracking() async {
        var asked = 0
        let b = board(service: FakeService(), asked: { asked += 1 })
        b.ownershipChecked(pro: false)
        await b.answer(.plain)
        XCTAssertEqual(asked, 0)
    }

    func testProNeverStartsAndPurchaseHidesSpace() async {
        let service = FakeService()
        let pro = board(service: service)
        pro.ownershipChecked(pro: true)
        XCTAssertEqual(pro.phase, .hidden)
        await pro.answer(.plain)
        XCTAssertEqual(service.starts, 0, "Pro startet das SDK nie")

        defaults.removePersistentDomain(forName: "fingra.placard.unit")
        let free = board(service: FakeService())
        free.ownershipChecked(pro: false)
        await free.answer(.plain)
        free.proChanged(true)
        XCTAssertEqual(free.phase, .hidden, "Kauf blendet den Platz sofort aus")
        XCTAssertFalse(free.offersPreference)
    }

    func testStoredChoiceSkipsQuestion() async {
        let first = board(service: FakeService())
        first.ownershipChecked(pro: false)
        await first.answer(.plain)
        let second = board(service: FakeService())
        second.ownershipChecked(pro: false)
        XCTAssertNotEqual(second.phase, .asking)
    }

    func testFailedStartDoesNotLoop() async {
        let service = FakeService()
        service.succeeds = false
        let b = board(service: service)
        b.ownershipChecked(pro: false)
        await b.answer(.plain)
        b.proChanged(false)
        XCTAssertEqual(service.starts, 1)
        XCTAssertEqual(b.phase, .hidden)
    }

    func testBuildWithoutSdkShowsNothing() {
        let b = board(service: nil)
        b.ownershipChecked(pro: false)
        XCTAssertEqual(b.phase, .hidden)
        XCTAssertFalse(b.offersPreference)
    }

    func testAutomationNeverStartsSdk() async {
        let service = FakeService()
        let b = board(service: service, run: PlacardRun(arguments: ["-fingraUITest"], environment: [:]))
        b.ownershipChecked(pro: false)
        XCTAssertEqual(b.phase, .hidden)
        await b.answer(.plain)
        XCTAssertEqual(service.starts, 0)
    }
}
