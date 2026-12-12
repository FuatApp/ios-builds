import XCTest

/// UI-Rauchtests mit -tiefwortUITest (Speicher im RAM, ohne Werbe-SDK).
final class TiefwortSmokeTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-tiefwortUITest", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + extra
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tab(_ app: XCUIApplication, _ name: String) {
        let button = app.buttons[name].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "Reiter \(name)")
        button.tap()
    }

    private func containsText(_ app: XCUIApplication, _ text: String) -> Bool {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.waitForExistence(timeout: 8)
    }

    /// Erststart → Lotung im Schnelldurchlauf → Ergebnis → Lernplan schließen → Heute zeigt das Tageswort.
    func testFirstLaunchSoundingToToday() {
        let app = launch()
        let german = app.buttons["pick.world.de"]
        XCTAssertTrue(german.waitForExistence(timeout: 15))
        german.tap()
        app.buttons["pick.start"].tap()
        let begin = app.buttons["sounding.begin"]
        XCTAssertTrue(begin.waitForExistence(timeout: 10))
        begin.tap()
        let yes = app.buttons["sounding.yes"]
        XCTAssertTrue(yes.waitForExistence(timeout: 10))
        let firstWord = element(app, "sounding.word").label
        yes.tap()
        app.buttons["sounding.no"].tap()
        XCTAssertNotEqual(element(app, "sounding.word").label, firstWord, "nächstes Wort erscheint")
        app.buttons["sounding.autopilot"].tap()

        XCTAssertTrue(element(app, "result.estimate").waitForExistence(timeout: 120), "Ergebnis mit Lotzahl")
        let plan = app.buttons["result.plan"]
        XCTAssertTrue(plan.waitForExistence(timeout: 5))
        plan.tap()
        let close = app.buttons["offer.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), "Lernplan mit Schließen-Kreuz")
        XCTAssertTrue(close.isHittable)
        close.tap()

        XCTAssertTrue(element(app, "today.word.0").waitForExistence(timeout: 15), "Heute zeigt das Tageswort")
        XCTAssertFalse(element(app, "inserat.strip").exists, "keine Werbung im UI-Test")
    }

    /// Duell: Code erzeugen, Code einfügen, spielen.
    /// Uhr gestreckt: auf langsamen CI-Simulatoren lief sonst eine Frage ab, bevor der Tipp ankam (Lauf 48993857027).
    func testDuelCodeRoundTrip() {
        let app = launch(["-tiefwortShowcase", "-tiefwortWorld", "de", "-tiefwortSlowClock"])
        tab(app, "Duell")
        let challenge = app.buttons["duel.challenge"]
        XCTAssertTrue(challenge.waitForExistence(timeout: 10))
        challenge.tap()
        play(app)
        let code = element(app, "duel.code")
        XCTAssertTrue(code.waitForExistence(timeout: 15), "Code nach dem Spiel")
        let text = code.label
        XCTAssertTrue(text.hasPrefix("L-"), "Code \(text)")

        app.navigationBars.buttons.firstMatch.tap()
        let field = element(app, "duel.field")
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(text + "\n")
        play(app)
        XCTAssertTrue(element(app, "duel.result").waitForExistence(timeout: 15), "Ergebniskarte")
        XCTAssertTrue(element(app, "duel.code").exists, "Antwort-Code zurück")
    }

    private func play(_ app: XCUIApplication) {
        for round in 0..<10 {
            let option = app.buttons["duel.option.0"]
            XCTAssertTrue(option.waitForExistence(timeout: 40), "Frage \(round + 1)")
            let enabled = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: option)
            wait(for: [enabled], timeout: 40)
            option.tap()
            Thread.sleep(forTimeInterval: 0.9)
        }
    }

    /// Pro-Seite: beide Preise, Wiederherstellen, EULA, Datenschutz.
    func testProPageShowsPricesAndLegalLinks() {
        let app = launch(["-tiefwortShowcase", "-tiefwortWorld", "de"])
        tab(app, "Mehr")
        let pro = app.buttons["more.lotpro"]
        XCTAssertTrue(pro.waitForExistence(timeout: 10))
        pro.tap()
        XCTAssertTrue(app.buttons["offer.close"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["offer.year"].exists)
        XCTAssertTrue(app.buttons["offer.life"].exists)
        XCTAssertTrue(containsText(app, "29,99"), "Jahrespreis")
        XCTAssertTrue(containsText(app, "49,99"), "Lifetime-Preis")
        XCTAssertTrue(element(app, "offer.restore").exists)
        XCTAssertTrue(element(app, "offer.eula").exists)
        XCTAssertTrue(element(app, "offer.privacy").exists)
        XCTAssertTrue(element(app, "offer.buy").isHittable, "Kaufknopf ohne Scrollen sichtbar")
        XCTAssertTrue(containsText(app, "automatisch"), "Verlängerungshinweis")
        XCTAssertTrue(element(app, "offer.ahead").exists, "Rechnung mit eigenen Zahlen")
    }

    /// Mehr → Quellen & Lizenzen nennt Wiktionary und CC BY-SA.
    func testSourcesNameWiktionary() {
        let app = launch(["-tiefwortShowcase", "-tiefwortWorld", "de"])
        tab(app, "Mehr")
        let sources = app.buttons["more.sources"]
        XCTAssertTrue(sources.waitForExistence(timeout: 10))
        sources.tap()
        XCTAssertTrue(containsText(app, "Wiktionary"))
        XCTAssertTrue(containsText(app, "CC BY-SA"))
    }

    /// Wortkarte und Abendrunde aus dem Vorführzustand.
    func testTodayWordCardAndEveningRound() {
        let app = launch(["-tiefwortShowcase", "-tiefwortWorld", "en", "-tiefwortPro"])
        let word = app.buttons["today.word.0"]
        XCTAssertTrue(word.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["today.word.2"].exists, "Pro: drei Tageswörter")
        word.tap()
        XCTAssertTrue(app.buttons["word.known"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        let evening = app.buttons["today.evening"]
        XCTAssertTrue(evening.waitForExistence(timeout: 10))
        evening.tap()
        // Pro: alle fälligen Wörter (mindestens drei Fragen).
        var asked = 0
        while !element(app, "dusk.score").exists && asked < 12 {
            let option = app.buttons["dusk.option.0"]
            XCTAssertTrue(option.waitForExistence(timeout: 10))
            option.tap()
            app.buttons["dusk.next"].tap()
            asked += 1
        }
        XCTAssertGreaterThanOrEqual(asked, 3)
        XCTAssertTrue(element(app, "dusk.score").waitForExistence(timeout: 10))
    }
}
