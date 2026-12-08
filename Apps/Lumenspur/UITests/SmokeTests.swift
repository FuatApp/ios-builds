import XCTest

/// Klick-Pfade im Simulator (ohne Kamera, ohne Werbe-SDK, „Fotos“ als Attrappe):
/// Beispielvideo → Ergebnis → Sichern → Pro-Seite, gesperrter Modus, Sucher ohne Kamera, Einstellungen.
final class SmokeTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 240
    }

    private func launch(pro: Bool = false, language: String = "en", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-lumenspurUITest", "-AppleLanguages", "(\(language))"] + extra
        if pro { app.launchArguments.append("-lumenspurPro") }
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["home.root"].firstMatch.waitForExistence(timeout: 20))
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    /// Scrollt, bis das Element antippbar ist, und tippt.
    private func reveal(_ app: XCUIApplication, _ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(app, id)
        XCTAssertTrue(target.waitForExistence(timeout: 10), "\(id) fehlt", file: file, line: line)
        var tries = 0
        while !target.isHittable && tries < 6 {
            app.swipeUp()
            tries += 1
        }
        target.tap()
    }

    func testSampleBecomesResultSavesAndOpensPaywall() {
        let app = launch()
        reveal(app, "tile.silk")
        reveal(app, "home.sample")
        XCTAssertTrue(element(app, "develop.root").waitForExistence(timeout: 90), "Ergebnis erscheint")
        XCTAssertTrue(element(app, "develop.picture").waitForExistence(timeout: 20), "Bild entwickelt")
        reveal(app, "develop.save")
        XCTAssertTrue(element(app, "develop.savedNote").waitForExistence(timeout: 20), "Sichern bestätigt")
        reveal(app, "develop.movie")
        XCTAssertTrue(element(app, "leaflet.root").waitForExistence(timeout: 10), "Entstehungsvideo öffnet Pro")
        XCTAssertTrue(element(app, "leaflet.buy").exists)
        XCTAssertTrue(element(app, "leaflet.restore").exists)
        XCTAssertTrue(element(app, "leaflet.once").exists)
        element(app, "leaflet.close").tap()
        reveal(app, "develop.done")
        XCTAssertTrue(element(app, "home.root").waitForExistence(timeout: 10))
        element(app, "home.shelf").tap()
        XCTAssertTrue(element(app, "shelf.item").waitForExistence(timeout: 10), "Bild liegt in der Galerie")
    }

    func testLockedModeOpensPaywall() {
        let app = launch()
        reveal(app, "tile.trails")
        reveal(app, "home.camera")
        XCTAssertTrue(element(app, "leaflet.root").waitForExistence(timeout: 10))
    }

    func testFinderWithoutCameraOffersExample() {
        let app = launch(extra: ["-lumenspurNoLens"])
        reveal(app, "home.camera")
        XCTAssertTrue(element(app, "finder.close").waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "finder.blocked").waitForExistence(timeout: 10), "kein Absturz ohne Kamera")
        element(app, "finder.trySample").tap()
        XCTAssertTrue(element(app, "develop.root").waitForExistence(timeout: 90))
    }

    func testProRendersMakingOfVideo() {
        let app = launch(pro: true)
        reveal(app, "tile.sparks")
        reveal(app, "home.sample")
        XCTAssertTrue(element(app, "develop.root").waitForExistence(timeout: 90))
        reveal(app, "develop.movie")
        XCTAssertTrue(element(app, "develop.movie.ready").waitForExistence(timeout: 120), "Entstehungsvideo fertig")
    }

    func testSettingsAndGermanTexts() {
        let app = launch(language: "de")
        element(app, "home.knobs").tap()
        XCTAssertTrue(element(app, "knobs.root").waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "knobs.restore").exists)
        XCTAssertTrue(app.staticTexts["Kauf wiederherstellen"].exists || app.buttons["Kauf wiederherstellen"].exists)
        element(app, "knobs.pro").tap()
        XCTAssertTrue(element(app, "leaflet.root").waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Einmalkauf. Kein Abo."].waitForExistence(timeout: 5))
    }
}
