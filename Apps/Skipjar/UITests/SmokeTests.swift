import XCTest

/// Rauchprobe der wichtigsten Wege mit -skipjarUITest (Speicher im RAM, Leitfaden statt Modell, kein Store, keine Werbung).
final class SmokeTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(day: String = "2027-01-05", _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-skipjarUITest", "-skipjarDay", day, "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + extra
        app.launch()
        return app
    }

    /// Einrichten: Zucker, Januar, Spitzname.
    private func setUpRound(_ app: XCUIApplication) {
        let sugar = app.buttons["setup.vice.sugar"]
        XCTAssertTrue(sugar.waitForExistence(timeout: 10), "Einrichten erscheint")
        sugar.tap()
        app.buttons["setup.forward"].tap()
        let january = app.buttons["setup.stretch.january"]
        XCTAssertTrue(january.waitForExistence(timeout: 5))
        january.tap()
        app.buttons["setup.forward"].tap()
        let name = app.textFields["setup.nickname"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Mia\n")
        let start = app.buttons["setup.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(app.buttons["jar.kept"].waitForExistence(timeout: 10), "Glas mit heute offen")
    }

    func testSetupKeepTodayAndOpenCard() {
        let app = launch()
        setUpRound(app)
        XCTAssertTrue(app.staticTexts["jar.phase"].label.contains("Day 5"), "Tag 5 am 05.01.")
        app.buttons["jar.kept"].tap()
        XCTAssertTrue(app.buttons["jar.undo"].waitForExistence(timeout: 8), "heute eingetragen")
        let share = app.buttons["jar.share"]
        share.tap()
        XCTAssertTrue(app.buttons["card.share"].waitForExistence(timeout: 10), "Karte gerendert und teilbar")
    }

    func testWaveOpensAndCloses() {
        let app = launch()
        setUpRound(app)
        app.buttons["jar.urge"].tap()
        let close = app.buttons["wave.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5), "Drang-Welle offen")
        close.tap()
        XCTAssertTrue(app.buttons["jar.urge"].waitForExistence(timeout: 5))
    }

    func testBuddyAnswersWithGuide() {
        let app = launch()
        setUpRound(app)
        app.tabBars.buttons["Buddy"].tap()
        let starter = app.buttons["buddy.starter.urge"]
        XCTAssertTrue(starter.waitForExistence(timeout: 5))
        starter.tap()
        let reply = app.descendants(matching: .any).matching(identifier: "buddy.line.reply").firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 10), "Begleiter antwortet")
        XCTAssertTrue(app.staticTexts["5 messages left today"].waitForExistence(timeout: 5), "Gratis-Grenze zählt")
    }

    func testCircleShowsInviteCode() {
        let app = launch()
        setUpRound(app)
        app.tabBars.buttons["Round"].tap()
        let code = app.staticTexts["circle.code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        XCTAssertTrue(code.label.hasPrefix("J-"), "Einladungs-Code sichtbar: \(code.label)")
        XCTAssertTrue(app.buttons["circle.invite"].exists)
        XCTAssertTrue(app.buttons["circle.stand"].exists)
    }

    func testPaywallFromMore() {
        let app = launch()
        setUpRound(app)
        app.tabBars.buttons["More"].tap()
        let pro = app.buttons["more.pro"]
        XCTAssertTrue(pro.waitForExistence(timeout: 5))
        pro.tap()
        XCTAssertTrue(app.buttons["pro.buy"].waitForExistence(timeout: 5), "Kaufknopf")
        XCTAssertTrue(app.buttons["pro.buy"].isHittable, "Kaufknopf ohne Scrollen sichtbar (fest unten)")
        XCTAssertTrue(app.buttons["pro.restore"].exists, "Wiederherstellen vor dem Kauf")
        XCTAssertTrue(app.buttons["pro.terms"].exists || app.links["pro.terms"].exists, "Nutzungsbedingungen")
        XCTAssertTrue(app.buttons["pro.privacy"].exists || app.links["pro.privacy"].exists, "Datenschutz")
        XCTAssertTrue(app.buttons["pro.buy"].label.contains("7.99"), "Preis im Knopf: \(app.buttons["pro.buy"].label)")
    }

    /// Store liefert nichts: Hinweis + „Erneut versuchen“ statt endlosem Laden, Wiederherstellen bleibt erreichbar.
    func testPaywallStoreUnreachable() {
        let app = launch(["-skipjarEmptyShelf"])
        setUpRound(app)
        app.tabBars.buttons["More"].tap()
        let pro = app.buttons["more.pro"]
        XCTAssertTrue(pro.waitForExistence(timeout: 5))
        pro.tap()
        let retry = app.buttons["pro.retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5), "Erneut versuchen sichtbar")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "pro.unreachable").firstMatch.exists, "Hinweis Store nicht erreichbar")
        XCTAssertFalse(app.buttons["pro.buy"].exists, "kein toter Kaufknopf")
        XCTAssertTrue(app.buttons["pro.restore"].exists, "Wiederherstellen bleibt")
        retry.tap()
        XCTAssertTrue(app.buttons["pro.retry"].waitForExistence(timeout: 5), "nach erneutem Versuch weiter ehrlicher Hinweis")
    }

    func testShowcaseRanking() {
        let app = launch(day: "2027-01-17", ["-skipjarShowcase"])
        app.tabBars.buttons["Round"].tap()
        let first = app.descendants(matching: .any).matching(identifier: "circle.row.1").firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertTrue(first.label.contains("Jonas"), "Jonas führt: \(first.label)")
    }
}
