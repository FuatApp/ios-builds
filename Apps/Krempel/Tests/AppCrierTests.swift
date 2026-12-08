import XCTest
@testable import Krempel

/// Stellt dem Marktschreier ein SDK nach, das nur mitschreibt.
@MainActor
final class WireRecorder {
    var boots: [Bool] = []
    var consents: [Bool] = []
    var preloads = 0
    var bootAnswer = true
    var breakOnHand = true
    var clipOnHand = true
    var clipPays = true
    var breaksShown = 0
    var clipsShown = 0

    var wire: CrierWire {
        CrierWire(
            boot: { _, personal, up in
                self.boots.append(personal)
                up(self.bootAnswer)
            },
            consent: { self.consents.append($0) },
            preload: { _, _, ping in
                self.preloads += 1
                ping()
            },
            breakLoaded: { self.breakOnHand },
            clipLoaded: { self.clipOnHand },
            playBreak: { after in
                guard self.breakOnHand else { return false }
                self.breaksShown += 1
                after()
                return true
            },
            playClip: { verdict in
                guard self.clipOnHand else { return false }
                self.clipsShown += 1
                verdict(self.clipPays)
                return true
            })
    }
}

@MainActor
final class AppCrierTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName = ""
    private var grant: AttGrant = .unasked
    /// Antwort, die die nachgestellte iOS-Abfrage setzt.
    private var promptAnswer: AttGrant = .refused
    private var prompts = 0
    private var now = Date(timeIntervalSince1970: 1_800_000_000)

    private let licence = StallLicence(appKey: "key1", billUnit: "bill1", breakUnit: "pause1", clipUnit: "clip1")
    private let realLaunch = CrierFlags.read(arguments: [], environment: [:])

    override func setUp() {
        super.setUp()
        suiteName = "krempel.crier.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        grant = .unasked
        promptAnswer = .refused
        prompts = 0
        now = Date(timeIntervalSince1970: 1_800_000_000)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func crier(flags: CrierFlags? = nil, recorder: WireRecorder?, licensed: Bool = true) -> Crier {
        let probe = AttProbe(read: { [unowned self] in self.grant },
                             prompt: { [unowned self] in
                                 self.prompts += 1
                                 self.grant = self.promptAnswer
                                 return self.promptAnswer
                             })
        return Crier(licence: licensed ? licence : nil, flags: flags ?? realLaunch, wire: recorder?.wire,
                     probe: probe, defaults: defaults, clock: { [unowned self] in self.now })
    }

    private func freeAndConfirmed(_ recorder: WireRecorder) async -> Crier {
        let c = crier(recorder: recorder)
        c.verdict(pro: false)
        await c.confirmNotice()
        return c
    }

    // MARK: Marktlizenz

    func testLicenceIgnoresPlaceholdersAndOtherVendors() {
        func plist(_ vendor: String, _ key: String, _ bill: String, pause: String? = nil, clip: String? = nil) -> [String: Any] {
            var d: [String: Any] = ["KrempelStall": vendor, "KrempelStallAppKey": key, "KrempelStallBannerUnit": bill]
            d["KrempelStallInterstitialUnit"] = pause
            d["KrempelStallRewardedUnit"] = clip
            return d
        }
        XCTAssertNil(StallLicence.parse(nil))
        XCTAssertNil(StallLicence.parse(plist("off", "a", "b")))
        XCTAssertNil(StallLicence.parse(plist("levelplay", "PLATZHALTER", "b")))
        XCTAssertNil(StallLicence.parse(plist("levelplay", "$(KEY)", "b")))
        XCTAssertNil(StallLicence.parse(plist("levelplay", "a", "  ")))
        let partial = StallLicence.parse(plist("LevelPlay", "a", "b", pause: "todo-later", clip: "c"))
        XCTAssertNil(partial?.breakUnit)
        XCTAssertEqual(partial?.clipUnit, "c")
    }

    func testBundleCarriesRealLicence() {
        XCTAssertNotNil(StallLicence.parse(Bundle.main.infoDictionary), "KrempelStall-Schlüssel fehlen oder sind Platzhalter")
    }

    // MARK: Testläufe

    func testScriptedLaunchNeverBoots() async {
        let recorder = WireRecorder()
        let flags = CrierFlags.read(arguments: ["-krempelUITest"], environment: [:])
        XCTAssertTrue(flags.scripted)
        let c = crier(flags: flags, recorder: recorder)
        c.verdict(pro: false)
        await c.confirmNotice()
        XCTAssertTrue(recorder.boots.isEmpty)
        XCTAssertEqual(prompts, 0, "Kein ATT in Testläufen")
        XCTAssertEqual(c.board, .none)
    }

    func testXCTestHostCountsAsScripted() {
        XCTAssertTrue(CrierFlags.read(arguments: [], environment: ["XCTestConfigurationFilePath": "/tmp/x"]).scripted)
    }

    func testMockBillOnlyWithFlagOutsideScreenshots() {
        XCTAssertTrue(CrierFlags.read(arguments: ["-krempelUITest", "-krempelBillMock"], environment: [:]).mockBill)
        XCTAssertFalse(CrierFlags.read(arguments: ["-krempelScreenshots", "-krempelBillMock"], environment: [:]).mockBill)
        XCTAssertFalse(CrierFlags.read(arguments: ["-krempelBillMock"], environment: [:]).mockBill)
    }

    // MARK: Zettel vor ATT (5.1.1(iv))

    func testNoticeFirstEngineWaits() {
        let recorder = WireRecorder()
        let c = crier(recorder: recorder)
        c.verdict(pro: false)
        XCTAssertEqual(c.board, .notice)
        XCTAssertTrue(recorder.boots.isEmpty, "Ohne Weiter kein SDK")
        XCTAssertEqual(prompts, 0, "ATT erst nach Weiter")
    }

    func testNextAlwaysLeadsToSystemPrompt() async {
        let recorder = WireRecorder()
        let c = await freeAndConfirmed(recorder)
        XCTAssertEqual(prompts, 1, "Weiter führt immer zur iOS-Abfrage")
        XCTAssertEqual(recorder.boots, [false], "Abgelehnt: allgemeine Anzeigen")
        await c.confirmNotice()
        XCTAssertEqual(prompts, 1, "Beantwortet: keine zweite Abfrage")
        XCTAssertEqual(recorder.boots.count, 1)
    }

    func testPersonalOnlyWithAllowedGrant() async {
        promptAnswer = .allowed
        let recorder = WireRecorder()
        let c = await freeAndConfirmed(recorder)
        XCTAssertEqual(recorder.boots, [true])
        XCTAssertEqual(c.grant, .allowed)
        grant = .refused // später in den iOS-Einstellungen entzogen
        c.rereadGrant()
        XCTAssertEqual(recorder.consents.last, false)
        XCTAssertEqual(c.grant, .refused)
        let flags = realLaunch
        for g in AttGrant.allCases {
            var s = CrierState(flags: flags, licensed: true, engineLinked: true)
            s.absorb(.grant(g))
            XCTAssertEqual(s.personal, g == .allowed, "\(g)")
        }
    }

    func testPromptNeverForScriptedProOrUnlicensed() {
        func asks(_ flags: CrierFlags, pro: Bool = false, licensed: Bool = true, grant: AttGrant = .unasked) -> Bool {
            var s = CrierState(flags: flags, licensed: licensed, engineLinked: true)
            s.absorb(.verdict(pro: pro))
            s.absorb(.grant(grant))
            return s.wantsAttPrompt
        }
        let scripted = CrierFlags.read(arguments: ["-krempelUITest"], environment: [:])
        XCTAssertTrue(asks(realLaunch))
        XCTAssertFalse(asks(realLaunch, grant: .refused))
        XCTAssertFalse(asks(scripted))
        XCTAssertFalse(asks(realLaunch, pro: true))
        XCTAssertFalse(asks(realLaunch, licensed: false))
    }

    func testSilentUntilStoreKitAnswered() async {
        let recorder = WireRecorder()
        let c = crier(recorder: recorder)
        await c.confirmNotice()
        XCTAssertTrue(recorder.boots.isEmpty, "Erst nach der StoreKit-Prüfung")
        XCTAssertEqual(c.board, .none)
    }

    func testBrokenBootLeavesBoardEmpty() async {
        let recorder = WireRecorder()
        recorder.bootAnswer = false
        let c = await freeAndConfirmed(recorder)
        XCTAssertEqual(c.board, .none)
        c.verdict(pro: false)
        XCTAssertEqual(recorder.boots.count, 1, "Kein zweiter Startversuch")
    }

    // MARK: Pro

    func testProSeesNothing() async {
        let recorder = WireRecorder()
        let c = crier(recorder: recorder)
        c.verdict(pro: true)
        await c.confirmNotice()
        XCTAssertTrue(recorder.boots.isEmpty)
        XCTAssertEqual(prompts, 0, "Pro: keine ATT-Abfrage")
        XCTAssertEqual(c.board, .none)
        XCTAssertFalse(c.showsSettingsRows)
        XCTAssertFalse(CrierVenue.allCases.contains { c.posts(at: $0) })
        c.closingBell()
        c.closingBell()
        XCTAssertEqual(recorder.breaksShown, 0)
        XCTAssertEqual(c.restockDeal(shopping: true, used: false, pro: true), .gratis)
    }

    func testBuyingProClearsTheBoard() async {
        let recorder = WireRecorder()
        let c = await freeAndConfirmed(recorder)
        XCTAssertTrue(c.posts(at: .lobby))
        c.tierFlip(pro: true)
        XCTAssertEqual(c.board, .none)
        XCTAssertFalse(c.posts(at: .lobby))
        XCTAssertFalse(c.clipReady)
    }

    func testProPreviewActsAsPro() {
        let flags = CrierFlags.read(arguments: ["-krempelUITest", "-krempelBillMock", "-krempelProPreview"], environment: [:])
        let c = crier(flags: flags, recorder: nil)
        c.verdict(pro: false)
        XCTAssertEqual(c.board, .none)
    }

    // MARK: Aushang

    func testBillOnlyInLobbyAndAlbum() async {
        XCTAssertEqual(Set(CrierVenue.allCases.filter(\.postsBill)), [.lobby, .album])
        let recorder = WireRecorder()
        let c = await freeAndConfirmed(recorder)
        XCTAssertEqual(c.board, .bill)
        for venue in CrierVenue.allCases {
            XCTAssertEqual(c.posts(at: venue), venue == .lobby || venue == .album, "\(venue)")
        }
    }

    // MARK: Pausen-Takt

    func testBreakOnlyAfterTheRun() {
        let busy = BreakTally(runsSince: 9, lastBreak: nil)
        for venue in CrierVenue.allCases where venue != .closing {
            XCTAssertFalse(busy.due(at: venue, now: now), "\(venue)")
        }
        XCTAssertTrue(BreakTally(runsSince: 2, lastBreak: nil).due(at: .closing, now: now))
        XCTAssertFalse(BreakTally(runsSince: 1, lastBreak: nil).due(at: .closing, now: now))
    }

    func testBreakEverySecondRunWithThreeMinutesRest() async {
        let recorder = WireRecorder()
        let c = await freeAndConfirmed(recorder)
        c.closingBell()
        XCTAssertEqual(recorder.breaksShown, 0, "Lauf 1: keine Pause")
        c.closingBell()
        XCTAssertEqual(recorder.breaksShown, 1, "Lauf 2: Pause")
        now += 60
        c.closingBell()
        now += 60
        c.closingBell()
        XCTAssertEqual(recorder.breaksShown, 1, "Unter 3 min: keine Pause")
        now += 61
        c.closingBell()
        XCTAssertEqual(recorder.breaksShown, 2, "3 min und 2 Läufe: wieder")
        c.closingBell()
        XCTAssertEqual(recorder.breaksShown, 2, "Direkt danach erst ein Lauf")
        XCTAssertFalse(c.airing)
    }

    func testTallyAndNoticeSurviveRestart() async {
        let recorder = WireRecorder()
        let first = await freeAndConfirmed(recorder)
        first.closingBell()
        let second = crier(recorder: recorder)
        XCTAssertEqual(second.tally.runsSince, 1)
        XCTAssertTrue(second.state.noticeConfirmed, "Zettel bleibt gelesen")
    }

    func testNoBreakWithoutLoadedAd() async {
        let recorder = WireRecorder()
        recorder.breakOnHand = false
        let c = await freeAndConfirmed(recorder)
        c.closingBell()
        c.closingBell()
        XCTAssertEqual(recorder.breaksShown, 0)
        XCTAssertEqual(c.tally.runsSince, 2, "Der Takt zählt weiter")
    }

    // MARK: Clip beim Nachfüllen

    func testRestockDeals() {
        XCTAssertEqual(RestockDeal.resolve(pro: false, shopping: true, used: false, clipLoaded: true), .forClip)
        XCTAssertEqual(RestockDeal.resolve(pro: false, shopping: true, used: false, clipLoaded: false), .closed)
        XCTAssertEqual(RestockDeal.resolve(pro: false, shopping: true, used: true, clipLoaded: true), .closed, "Einmal pro Markttag")
        XCTAssertEqual(RestockDeal.resolve(pro: false, shopping: false, used: false, clipLoaded: true), .closed, "Nur im Einkauf")
        XCTAssertEqual(RestockDeal.resolve(pro: true, shopping: true, used: false, clipLoaded: false), .gratis)
    }

    func testClipRewardsOnlyWhenEarned() async {
        let recorder = WireRecorder()
        let c = await freeAndConfirmed(recorder)
        XCTAssertEqual(c.restockDeal(shopping: true, used: false, pro: false), .forClip)
        var rewards: [Bool] = []
        c.rollClip { rewards.append($0) }
        recorder.clipPays = false
        c.rollClip { rewards.append($0) }
        XCTAssertEqual(rewards, [true, false])
        XCTAssertEqual(recorder.clipsShown, 2)
    }

    func testNoClipInScriptedRuns() {
        let flags = CrierFlags.read(arguments: ["-krempelUITest", "-krempelBillMock"], environment: [:])
        let c = crier(flags: flags, recorder: nil)
        c.verdict(pro: false)
        XCTAssertEqual(c.restockDeal(shopping: true, used: false, pro: false), .closed)
        var rewards: [Bool] = []
        c.rollClip { rewards.append($0) }
        XCTAssertEqual(rewards, [false])
    }
}
