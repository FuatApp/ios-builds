import XCTest

/// Store-Bilder (nur Workflow skipjar-screenshots; app-ci überspringt diese Klasse).
/// Vorgeführte Runde: Zucker, Januar, Tag 17, drei Freunde. Anhänge heißen <locale>_<nn>_<name>.
final class ScreenshotTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testStoreScenesGerman() { shoot(language: "de", locale: "de_DE") }
    func testStoreScenesEnglish() { shoot(language: "en", locale: "en_US") }

    private func shoot(language: String, locale: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-skipjarUITest", "-skipjarShowcase", "-skipjarDay", "2027-01-17",
                               "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launch()
        // iPhone: Tab-Leiste unten; iPad (iOS 18+): Leiste oben. Beides sind Knöpfe mit dem Tab-Namen.
        let names = language == "de" ? ["Glas", "Begleiter", "Runde", "Mehr"] : ["Jar", "Buddy", "Round", "More"]
        func tab(_ index: Int) {
            let button = app.buttons[names[index]].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 10), "Tab \(names[index])")
            button.tap()
        }

        // 1 Glas (heute schon eingetragen)
        XCTAssertTrue(app.buttons["jar.share"].waitForExistence(timeout: 15))
        snap(app, language, 1, "jar")

        // 2 Begleiter mit Antwort
        tab(1)
        let starter = app.buttons["buddy.starter.party"]
        XCTAssertTrue(starter.waitForExistence(timeout: 5))
        starter.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "buddy.line.reply").firstMatch.waitForExistence(timeout: 10))
        snap(app, language, 2, "buddy")

        // 3 Runde mit Rangliste
        tab(2)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "circle.row.1").firstMatch.waitForExistence(timeout: 5))
        snap(app, language, 3, "round")

        // 4 Tageskarte
        tab(0)
        app.buttons["jar.share"].tap()
        XCTAssertTrue(app.buttons["card.share"].waitForExistence(timeout: 10))
        snap(app, language, 4, "card")
        // Schließen-Knopf statt Wischen: auf dem iPad blieb das Blatt sonst offen und überdeckte den Drang-Knopf.
        app.buttons["card.close"].tap()
        let cardGone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.buttons["card.share"])
        wait(for: [cardGone], timeout: 10)

        // 5 Drang-Welle
        let urge = app.buttons["jar.urge"]
        XCTAssertTrue(urge.waitForExistence(timeout: 10))
        XCTAssertTrue(urge.isHittable, "Drang-Knopf frei")
        urge.tap()
        XCTAssertTrue(app.buttons["wave.close"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 2.2)
        snap(app, language, 5, "wave")
        app.buttons["wave.close"].tap()

        // 6 Pro als Kassenzettel
        tab(3)
        let pro = app.buttons["more.pro"]
        XCTAssertTrue(pro.waitForExistence(timeout: 5))
        pro.tap()
        XCTAssertTrue(app.buttons["pro.buy"].waitForExistence(timeout: 10))
        snap(app, language, 6, "pro")
    }

    private func snap(_ app: XCUIApplication, _ language: String, _ number: Int, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = String(format: "%@_%02d_%@", language, number, name)
        shot.lifetime = .keepAlways
        add(shot)
    }
}
