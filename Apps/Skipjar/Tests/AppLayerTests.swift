import JarCore
import XCTest
@testable import Skipjar

/// Werbe-Regeln, Gratis-Grenzen, Begleiter-Leitfaden und Sicherheitsweiche, ohne UI.
@MainActor
final class AppLayerTests: XCTestCase {
    // MARK: Gratis-Grenzen

    func testFreeTier() {
        XCTAssertTrue(GratisLimits.mayOpenRound(openRounds: 0, pro: false))
        XCTAssertFalse(GratisLimits.mayOpenRound(openRounds: 1, pro: false))
        XCTAssertTrue(GratisLimits.mayOpenRound(openRounds: 3, pro: true))
        XCTAssertEqual(GratisLimits.buddyLeft(used: 2, bonus: 0, pro: false), 4)
        XCTAssertEqual(GratisLimits.buddyLeft(used: 9, bonus: 3, pro: false), 0)
        XCTAssertNil(GratisLimits.buddyLeft(used: 99, bonus: 0, pro: true))
        XCTAssertFalse(GratisLimits.allows(.open, vice: .sugar, pro: false))
        XCTAssertFalse(GratisLimits.allows(.january, vice: .custom, pro: false))
        XCTAssertTrue(GratisLimits.allows(.lent, vice: .alcohol, pro: false))
    }

    // MARK: Werbung

    func testGateCombinations() {
        var gate = BillboardGate(pro: nil, hasKeys: true, sdkLinked: true, rehearsal: false)
        XCTAssertFalse(gate.adsPossible, "Kaufstatus offen: keine Werbung")
        gate.pro = false
        XCTAssertTrue(gate.wantsNotice)
        XCTAssertFalse(gate.mayBoot, "erst der Hinweis")
        gate.noticeSeen = true
        XCTAssertFalse(gate.mayBoot, "erst die iOS-Antwort")
        gate.answer = .no
        XCTAssertTrue(gate.mayBoot)
        XCTAssertFalse(gate.personal)
        gate.pipe = .live
        XCTAssertTrue(gate.mayShow)
        gate.pro = true
        XCTAssertFalse(gate.mayShow, "Pro ist werbefrei")
        XCTAssertFalse(BillboardGate(pro: false, hasKeys: true, sdkLinked: true, rehearsal: true).adsPossible, "Testlauf")
        XCTAssertFalse(BillboardGate(pro: false, hasKeys: false, sdkLinked: true, rehearsal: false).adsPossible)
    }

    func testKeysFromInfo() {
        let full: [String: Any] = ["SkipjarAds": "levelplay", "SkipjarAdsKey": "k", "SkipjarAdsBanner": "b",
                                   "SkipjarAdsInterstitial": "i", "SkipjarAdsRewarded": "r"]
        XCTAssertEqual(BillboardKeys.from(full)?.banner, "b")
        var off = full
        off["SkipjarAds"] = "off"
        XCTAssertNil(BillboardKeys.from(off))
        var hole = full
        hole["SkipjarAdsRewarded"] = " "
        XCTAssertNil(BillboardKeys.from(hole))
    }

    func testBannerSpots() {
        XCTAssertTrue(AdSpot.jar.carriesBanner)
        XCTAssertFalse(AdSpot.buddy.carriesBanner)
        XCTAssertFalse(AdSpot.wave.carriesBanner)
        XCTAssertFalse(AdSpot.card.carriesBanner)
    }

    func testShareRhythm() {
        var rhythm = ShareRhythm()
        let start = Date(timeIntervalSince1970: 1_000_000)
        rhythm.countShare()
        rhythm.countShare()
        XCTAssertFalse(rhythm.isDue(at: start))
        rhythm.countShare()
        XCTAssertTrue(rhythm.isDue(at: start))
        rhythm.markShown(at: start)
        for _ in 0..<3 { rhythm.countShare() }
        XCTAssertFalse(rhythm.isDue(at: start.addingTimeInterval(200)), "vier Minuten Ruhe")
        XCTAssertTrue(rhythm.isDue(at: start.addingTimeInterval(241)))
    }

    func testBillboardFlowWithFakePipe() async {
        let defaults = UserDefaults(suiteName: "skipjar.tests.\(UUID().uuidString)")!
        let pipe = FakePipe()
        var asked = 0
        let tracking = TrackingAsk(peek: { .open }, ask: {
            asked += 1
            return .no
        })
        let keys = BillboardKeys(appKey: "k", banner: "b", interstitial: "i", rewarded: "r")
        var now = Date(timeIntervalSince1970: 5_000)
        let board = Billboard(keys: keys, pipe: pipe, tracking: tracking, defaults: defaults, rehearsal: false, clock: { now })
        board.settlePro(false)
        XCTAssertTrue(board.wantsNotice)
        XCTAssertEqual(pipe.boots, 0, "nie vor dem Hinweis")
        await board.noticeAccepted()
        XCTAssertEqual(asked, 1)
        XCTAssertEqual(pipe.boots, 1)
        XCTAssertEqual(pipe.lastPersonal, false)
        XCTAssertEqual(board.bannerUnit(for: .jar), "b")
        XCTAssertNil(board.bannerUnit(for: .buddy))
        for _ in 0..<3 { board.cardShared() }
        XCTAssertEqual(pipe.fullscreens, 1)
        now = now.addingTimeInterval(30)
        for _ in 0..<3 { board.cardShared() }
        XCTAssertEqual(pipe.fullscreens, 1, "Ruhezeit")
        board.settlePro(true)
        XCTAssertNil(board.bannerUnit(for: .jar))
        board.cardShared()
        XCTAssertEqual(pipe.fullscreens, 1)
    }

    // MARK: Begleiter

    func testGuideLinesAreTranslatedAndFilled() {
        let context = BuddyContext(vice: .sugar, dayNumber: 9, length: 31, kept: 8, slips: 1, german: false)
        for topic in Topic.allCases {
            for turn in 0..<3 {
                let line = GuideVoice.line(for: topic, turn: turn, context: context)
                XCTAssertFalse(line.hasPrefix("guide."), "fehlender Text \(topic) \(turn)")
                XCTAssertFalse(line.contains("{"), "Platzhalter offen: \(line)")
            }
        }
    }

    func testSafetySwitchBeatsEveryVoice() async {
        let voice = CountingVoice()
        let desk = BuddyDesk(voice: voice)
        let context = BuddyContext(vice: .alcohol, dayNumber: 3, length: 31, kept: 2, slips: 0, german: true)
        var counted = 0
        let result = await desk.send("Mir zittern die Hände und ich habe Herzrasen", context: context, left: 5) { counted += 1 }
        XCTAssertEqual(result, .blocked)
        XCTAssertTrue(desk.helpRequested)
        XCTAssertEqual(voice.calls, 0, "kein Modell bei Entzugszeichen")
        XCTAssertEqual(counted, 0, "zählt nicht gegen die Grenze")
        let limited = await desk.send("Lust auf Wein", context: context, left: 0) { counted += 1 }
        XCTAssertEqual(limited, .limit)
        let normal = await desk.send("Lust auf Wein", context: context, left: 2) { counted += 1 }
        XCTAssertEqual(normal, .answered)
        XCTAssertEqual(voice.calls, 1)
        XCTAssertEqual(counted, 1)
    }

    // MARK: Speicher

    func testShowcaseLedgerShape() {
        let ledger = Pantry.showcaseLedger(today: DayStamp(year: 2027, month: 1, day: 17))
        XCTAssertEqual(ledger.pledges.first?.keptDays, 16)
        XCTAssertEqual(ledger.pledges.first?.slips, 1)
        XCTAssertEqual(ledger.huddles.values.first?.mates.count, 3)
    }

    func testPantryJoinAndAbsorbInRehearsal() {
        let pantry = Pantry(flags: StartFlags(arguments: ["-skipjarUITest", "-skipjarDay", "2027-01-05"]))
        pantry.finishSetup(nickname: "Mia", habits: Habits())
        let invite = Invitation(roundID: "7K2Q9XMA", vice: .sugar, stretch: .january, start: DayStamp(year: 2027, month: 1, day: 1),
                                length: 31, host: "Jonas")
        XCTAssertEqual(pantry.join(invite, pro: false), .joined)
        XCTAssertEqual(pantry.join(invite, pro: false), .alreadyIn)
        let other = Invitation(roundID: "ZZZZ1111", vice: .alcohol, stretch: .january, start: DayStamp(year: 2027, month: 1, day: 1),
                               length: 31, host: "Can")
        XCTAssertEqual(pantry.join(other, pro: false), .needsPro)
        XCTAssertEqual(pantry.absorb(Standing(roundID: "7K2Q9XMA", nickname: "Jonas", dayNumber: 5, kept: 5, slips: 0)), .refreshed("Jonas"))
        pantry.record(.kept, on: pantry.today, in: "7K2Q9XMA")
        let rows = pantry.standings(for: pantry.focus!)
        XCTAssertEqual(rows.first?.nickname, "Jonas")
        XCTAssertEqual(rows.last?.isSelf, true)
        XCTAssertEqual(pantry.myStanding(for: pantry.focus!).dayNumber, 5)
    }
}

/// Werbe-Attrappe: zählt Starts und Vollbilder, alles sofort „geladen“.
@MainActor
final class FakePipe: AdPipe {
    var boots = 0
    var fullscreens = 0
    var lastPersonal: Bool?

    func boot(appKey: String, personal: Bool, finished: @escaping @MainActor (Bool) -> Void) {
        boots += 1
        lastPersonal = personal
        finished(true)
    }

    func setPersonal(_ personal: Bool) { lastPersonal = personal }
    func warmUp(fullscreenUnit: String, videoUnit: String) {}
    var fullscreenReady: Bool { true }
    var videoReady: Bool { true }

    func showFullscreen(after: @escaping @MainActor () -> Void) -> Bool {
        fullscreens += 1
        after()
        return true
    }

    func showVideo(rewarded: @escaping @MainActor (Bool) -> Void) -> Bool {
        rewarded(true)
        return true
    }
}

/// Stimme, die nur mitzählt.
@MainActor
final class CountingVoice: BuddyVoice {
    let onDevice = false
    var calls = 0

    func reply(to message: String, context: BuddyContext) async -> String {
        calls += 1
        return "ok"
    }
}
