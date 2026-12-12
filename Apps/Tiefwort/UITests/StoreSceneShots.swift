import XCTest

/// Store-Bilder (nur Workflow tiefwort-screenshots; app-ci überspringt diese Klasse).
/// Vorführzustand: zwei Lotungen, Tageswort, Duell. Anhänge heißen <sprache>_<nn>_<name>.
final class ScreenshotTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testStoreScenesGerman() { shoot(language: "de", locale: "de_DE") }
    func testStoreScenesEnglish() { shoot(language: "en", locale: "en_US") }

    private func shoot(language: String, locale: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-tiefwortUITest", "-tiefwortShowcase", "-tiefwortWorld", language,
                               "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launch()
        let names = language == "de" ? ["Heute", "Lotung", "Duell", "Mehr"] : ["Today", "Sounding", "Duel", "More"]
        func tab(_ index: Int) {
            let button = app.buttons[names[index]].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 10), "Reiter \(names[index])")
            button.tap()
        }
        func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

        // 1 Lotung: ein Wort groß, das Lot ist schon ein Stück gesunken.
        tab(1)
        let sound = app.buttons["chart.sound"]
        XCTAssertTrue(sound.waitForExistence(timeout: 10))
        sound.tap()
        let begin = app.buttons["sounding.begin"]
        XCTAssertTrue(begin.waitForExistence(timeout: 10))
        begin.tap()
        for step in 0..<23 {
            let button = app.buttons[step % 3 == 2 ? "sounding.no" : "sounding.yes"]
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            button.tap()
        }
        Thread.sleep(forTimeInterval: 0.8)
        snap(app, language, 1, "sounding")
        app.buttons["sounding.cancel"].firstMatch.tap()

        // 2 Ergebnis: Lotzahl, Bereich, Tiefenprofil, Tiefenstufe.
        XCTAssertTrue(element("result.estimate").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.6)
        snap(app, language, 2, "result")
        let card = app.buttons["result.card.share"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()
        XCTAssertTrue(app.buttons["card.send"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.6)
        // iPad: Die Karte ist dort ein kleines Blatt, deshalb steht an Stelle 6 „Heute“.
        let pad = app.windows.firstMatch.frame.width > 700
        if pad { extra(app, language, "card") } else { snap(app, language, 6, "card") }
        app.buttons["card.away"].tap()

        // 3 Duell: erste Frage läuft.
        tab(2)
        let challenge = app.buttons["duel.challenge"]
        XCTAssertTrue(challenge.waitForExistence(timeout: 10))
        challenge.tap()
        XCTAssertTrue(element("duel.word").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2.2)
        snap(app, language, 3, "duel")
        app.navigationBars.buttons.firstMatch.tap()

        // 4 Widget-Galerie.
        tab(0)
        let widgets = app.buttons["today.widgets"]
        XCTAssertTrue(widgets.waitForExistence(timeout: 10))
        if pad { snap(app, language, 6, "today") } else { extra(app, language, "today") }
        widgets.tap()
        XCTAssertTrue(element("gallery.root").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.6)
        snap(app, language, 4, "widgets")
        app.navigationBars.buttons.firstMatch.tap()

        // 5 Wortkarte.
        let word = app.buttons["today.word.0"]
        XCTAssertTrue(word.waitForExistence(timeout: 10))
        word.tap()
        XCTAssertTrue(app.buttons["word.known"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.6)
        snap(app, language, 5, "word")
        app.navigationBars.buttons.firstMatch.tap()

        // Pro-Seite: nur für die Kauf-Prüfung, kein Store-Bild (2.3.7: keine Preise in Screenshots).
        tab(3)
        let pro = app.buttons["more.lotpro"]
        XCTAssertTrue(pro.waitForExistence(timeout: 10))
        pro.tap()
        XCTAssertTrue(app.buttons["offer.buy"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.8)
        extra(app, language, "plan")
    }

    /// Nur zur Sichtprüfung, kein Store-Bild.
    private func extra(_ app: XCUIApplication, _ language: String, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "extra_" + language + "_" + name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func snap(_ app: XCUIApplication, _ language: String, _ number: Int, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = String(format: "%@_%02d_%@", language, number, name)
        shot.lifetime = .keepAlways
        add(shot)
    }
}
