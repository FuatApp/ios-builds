import LumenCore
import XCTest
@testable import Lumenspur

/// Werbung (Hinweis → ATT → SDK, Takt, Orte) und was Gratis/Pro dürfen.
@MainActor
final class LanternAndAccessTests: XCTestCase {
    final class FakeEngine: LanternEngine {
        var started: [(String, Bool)] = []
        var consent: [Bool] = []
        var fullscreenLoaded = true
        var bonusLoaded = true
        var interstitialsShown = 0
        var answer = true
        var holdsStart = false
        var late: (@MainActor (Bool) -> Void)?
        var prepared = 0
        var stoodDown = 0

        func start(appKey: String, personalized: Bool, done: @escaping @MainActor (Bool) -> Void) {
            started.append((appKey, personalized))
            if holdsStart { late = done } else { done(answer) }
        }
        func updateConsent(personalized: Bool) { consent.append(personalized) }
        func prepare(interstitial: String?, rewarded: String?) { prepared += 1 }
        func standDown() { stoodDown += 1 }
        func presentInterstitial(closed: @escaping @MainActor () -> Void) -> Bool {
            interstitialsShown += 1
            closed()
            return true
        }
        func presentRewarded(earned: @escaping @MainActor (Bool) -> Void) -> Bool {
            earned(true)
            return true
        }
    }

    private let licence = AdKitLicence(appKey: "key", bannerID: "b", fullscreenID: "i", bonusID: "r")

    private func shelf() -> UserDefaults { UserKnobs.scratch(named: "lumenspur.tests.\(UUID().uuidString)") }

    private func gate(_ start: TrackStance, answer: TrackStance, asked: @escaping () -> Void = {}) -> TrackingGate {
        var current = start
        return TrackingGate(current: { current }, request: {
            asked()
            current = answer
            return answer
        })
    }

    func testNoticeComesFirstThenSystemPromptThenSDKWithMatchingPersonalisation() async {
        let engine = FakeEngine()
        var asked = 0
        let lantern = AdLantern(licence: licence, engine: engine, gate: gate(.undecided, answer: .declined) { asked += 1 },
                                shelf: shelf(), scripted: false)
        lantern.proSettled(false)
        XCTAssertTrue(lantern.showsNotice, "Hinweis vor dem Start")
        XCTAssertTrue(engine.started.isEmpty, "SDK startet nicht vor dem Hinweis")
        XCTAssertNil(lantern.bannerSlotID(at: .shelf))

        await lantern.noticeConfirmed()
        XCTAssertEqual(asked, 1, "nach „Weiter“ fragt iOS genau einmal")
        XCTAssertFalse(lantern.showsNotice)
        XCTAssertEqual(engine.started.count, 1)
        XCTAssertEqual(engine.started.first?.1, false, "abgelehnt → nicht personalisiert")
        XCTAssertEqual(lantern.stance, .declined)
        XCTAssertEqual(lantern.bannerSlotID(at: .shelf), "b")
    }

    func testGrantedTrackingPersonalises() async {
        let engine = FakeEngine()
        let lantern = AdLantern(licence: licence, engine: engine, gate: gate(.undecided, answer: .granted),
                                shelf: shelf(), scripted: false)
        lantern.proSettled(false)
        await lantern.noticeConfirmed()
        XCTAssertEqual(engine.started.first?.1, true)
    }

    func testAlreadyDecidedSkipsSystemPrompt() async {
        let engine = FakeEngine()
        var asked = 0
        let lantern = AdLantern(licence: licence, engine: engine, gate: gate(.blocked, answer: .granted) { asked += 1 },
                                shelf: shelf(), scripted: false)
        lantern.proSettled(false)
        await lantern.noticeConfirmed()
        XCTAssertEqual(asked, 0)
        XCTAssertEqual(engine.started.first?.1, false)
    }

    func testProNeverStartsTheSDK() async {
        let engine = FakeEngine()
        let lantern = AdLantern(licence: licence, engine: engine, gate: gate(.granted, answer: .granted),
                                shelf: shelf(), scripted: false)
        lantern.proSettled(true)
        XCTAssertFalse(lantern.showsNotice)
        await lantern.noticeConfirmed()
        XCTAssertTrue(engine.started.isEmpty)
        XCTAssertNil(lantern.bannerSlotID(at: .shelf))
        lantern.afterSave(); lantern.afterSave(); lantern.afterSave()
        XCTAssertEqual(engine.interstitialsShown, 0)
    }

    func testNothingStartsBeforeThePurchaseCheck() async {
        let engine = FakeEngine()
        let store = shelf()
        store.set(true, forKey: AdLantern.noticeKey)
        let lantern = AdLantern(licence: licence, engine: engine, gate: gate(.granted, answer: .granted),
                                shelf: store, scripted: false)
        lantern.recheckStance()
        XCTAssertFalse(lantern.showsNotice)
        XCTAssertTrue(engine.started.isEmpty, "Kaufstatus offen: kein SDK")
        lantern.proSettled(false)
        XCTAssertEqual(engine.started.count, 1)
        XCTAssertEqual(engine.prepared, 1)
    }

    func testBuyingProWhileTheSDKStartsLoadsNoAds() async {
        let engine = FakeEngine()
        engine.holdsStart = true
        let lantern = AdLantern(licence: licence, engine: engine, gate: gate(.declined, answer: .declined),
                                shelf: shelf(), scripted: false)
        lantern.proSettled(false)
        await lantern.noticeConfirmed()
        lantern.proSettled(true)
        engine.late?(true)
        XCTAssertEqual(engine.prepared, 0, "nach dem Kauf wird nichts mehr geladen")
        XCTAssertEqual(engine.stoodDown, 1)
        XCTAssertNil(lantern.bannerSlotID(at: .shelf))
    }

    func testScriptedRunsAndMissingLicenceStayAdFree() {
        let engine = FakeEngine()
        let scripted = AdLantern(licence: licence, engine: engine, gate: gate(.undecided, answer: .granted),
                                 shelf: shelf(), scripted: true)
        scripted.proSettled(false)
        XCTAssertFalse(scripted.showsNotice)
        let unlicensed = AdLantern(licence: nil, engine: engine, gate: gate(.undecided, answer: .granted),
                                   shelf: shelf(), scripted: false)
        unlicensed.proSettled(false)
        XCTAssertFalse(unlicensed.showsNotice)
        XCTAssertFalse(unlicensed.hasAdSection)
    }

    func testInterstitialOnlyEveryThirdSaveAndThreeMinutesApart() async {
        let engine = FakeEngine()
        var clock = Date(timeIntervalSince1970: 1_000_000)
        let lantern = AdLantern(licence: licence, engine: engine, gate: gate(.declined, answer: .declined),
                                shelf: shelf(), scripted: false, now: { clock })
        lantern.proSettled(false)
        await lantern.noticeConfirmed()
        lantern.afterSave(); lantern.afterSave()
        XCTAssertEqual(engine.interstitialsShown, 0)
        lantern.afterSave()
        XCTAssertEqual(engine.interstitialsShown, 1, "drittes Sichern")
        clock = clock.addingTimeInterval(60)
        lantern.afterSave(); lantern.afterSave(); lantern.afterSave()
        XCTAssertEqual(engine.interstitialsShown, 1, "keine zweite innerhalb von 3 Minuten")
        clock = clock.addingTimeInterval(130)
        lantern.afterSave()
        XCTAssertEqual(engine.interstitialsShown, 2)
    }

    func testBannersOnlyInGalleryAndSettings() {
        let allowed = LanternSpot.allCases.filter(\.takesBanner)
        XCTAssertEqual(Set(allowed), [.shelf, .knobs])
        XCTAssertFalse(LanternSpot.finder.takesBanner)
        XCTAssertFalse(LanternSpot.exposing.takesBanner)
        XCTAssertFalse(LanternSpot.launch.takesBanner)
    }

    func testLicenceParsing() {
        XCTAssertNil(AdKitLicence.read(["LumenspurAdKit": "off", "LumenspurAdKitKey": "x"]))
        XCTAssertNil(AdKitLicence.read(["LumenspurAdKit": "levelplay", "LumenspurAdKitKey": "$(KEY)"]))
        let parsed = AdKitLicence.read(["LumenspurAdKit": "levelplay", "LumenspurAdKitKey": "abc",
                                        "LumenspurAdKitBanner": "b1", "LumenspurAdKitRewarded": ""])
        XCTAssertEqual(parsed, AdKitLicence(appKey: "abc", bannerID: "b1", fullscreenID: nil, bonusID: nil))
        // Die App selbst trägt einen vollständigen Zugang (project.yml).
        let shipped = AdKitLicence.read(Bundle.main.infoDictionary)
        XCTAssertEqual(shipped?.appKey, "2a5301595")
        XCTAssertNotNil(shipped?.fullscreenID)
        XCTAssertNotNil(shipped?.bonusID)
    }

    // MARK: Gratis und Pro

    func testFreeAndProAccess() {
        XCTAssertEqual(ShotMode.allCases.filter(\.isFree), [.lightPaint, .silk])
        for mode in ShotMode.allCases { XCTAssertTrue(AccessRules.modeOpen(mode, pro: true)) }
        XCTAssertFalse(AccessRules.modeOpen(.trails, pro: false))
        XCTAssertEqual(AccessRules.secondsCap(pro: false), 15)
        XCTAssertNil(AccessRules.secondsCap(pro: true))
        XCTAssertTrue(AccessRules.importOpen(pro: false, firstImportUsed: false, vouchers: 0))
        XCTAssertFalse(AccessRules.importOpen(pro: false, firstImportUsed: true, vouchers: 0))
        XCTAssertTrue(AccessRules.importOpen(pro: false, firstImportUsed: true, vouchers: 1))
        XCTAssertFalse(AccessRules.heifOpen(pro: false))
        XCTAssertEqual(AccessRules.longEdge(pro: false, wantsUHD: true), 1920)
        XCTAssertEqual(AccessRules.longEdge(pro: true, wantsUHD: true), 3840)
    }

    func testModeLaws() {
        XCTAssertEqual(ShotMode.lightPaint.law(framesPerSecond: 30), .brightest)
        XCTAssertEqual(ShotMode.silk.law(framesPerSecond: 30), .mean)
        XCTAssertEqual(ShotMode.rearFlash.law(framesPerSecond: 30), .rearCurtain)
        guard case .ember(let keep) = ShotMode.sparks.law(framesPerSecond: 30) else { return XCTFail() }
        XCTAssertEqual(pow(Double(keep), 90), 0.5, accuracy: 0.001, "3 s Halbwertszeit bei 30 Bildern/s")
        for mode in ShotMode.allCases { XCTAssertNotNil(Bundle.main.url(forResource: mode.demoClip, withExtension: "mp4")) }
    }

    func testCurveAndSizes() {
        let curve = DevelopCurve(gain: 2, blackPoint: 0.2)
        XCTAssertEqual(curve.apply(0.1), 0)
        XCTAssertEqual(curve.apply(0.6), 1, accuracy: 1e-6)
        XCTAssertEqual(curve.apply(0.3), 0.25, accuracy: 1e-6)
        XCTAssertEqual(DevelopCurve(gain: 99, blackPoint: -1), DevelopCurve(gain: 4, blackPoint: 0))
        XCTAssertEqual(PlateSize(width: 3840, height: 2160).fitted(longEdge: 1920), PlateSize(width: 1920, height: 1080))
        XCTAssertEqual(PlateSize(width: 640, height: 480).fitted(longEdge: 1920), PlateSize(width: 640, height: 480))
        XCTAssertEqual(QuarterTurn(transform: CGAffineTransform(rotationAngle: .pi / 2)), .clockwise)
        XCTAssertEqual(QuarterTurn(transform: CGAffineTransform(rotationAngle: -.pi / 2)), .counterClockwise)
        XCTAssertEqual(QuarterTurn(transform: CGAffineTransform(rotationAngle: .pi)), .half)
        XCTAssertEqual(QuarterTurn(transform: .identity), .none)
    }

    func testSteadyMeterNeedsOneCalmSecond() {
        let meter = SteadyMeter()
        let start = Date()
        for step in 0 ..< 40 { meter.take(0.001, at: start.addingTimeInterval(Double(step) * 0.05)) }
        XCTAssertEqual(meter.reading, .steady)
        meter.take(2.0, at: start.addingTimeInterval(3))
        XCTAssertEqual(meter.reading, .moving)
    }

    func testClockText() {
        XCTAssertEqual(ClockText.span(7.42), "0:07.4")
        XCTAssertEqual(ClockText.span(723), "12:03")
    }

    func testLaunchArgumentsOnlyInScriptedRuns() {
        XCTAssertFalse(BootArgs(["-lumenspurPro"]).pretendPro, "Pro-Schalter wirkt nur in Testläufen")
        let shots = BootArgs(["-lumenspurScreens", "-lumenspurPro", "-lumenspurScene", "shelf"])
        XCTAssertTrue(shots.pretendPro)
        XCTAssertEqual(shots.scene, "shelf")
        XCTAssertNil(BootArgs(["-lumenspurScene", "shelf"]).scene)
    }
}
