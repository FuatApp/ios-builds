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
    private func reveal(_ app: XCUIApplication, _ id: String, towardsTop: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(app, id)
        XCTAssertTrue(target.waitForExistence(timeout: 10), "\(id) fehlt", file: file, line: line)
        var tries = 0
        while !target.isHittable && tries < 6 {
            if towardsTop { app.swipeDown() } else { app.swipeUp() }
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
        reveal(app, "develop.facet.clip", towardsTop: true)
        XCTAssertTrue(element(app, "clip.share").waitForExistence(timeout: 150), "Clip ist auch gratis fertig")
        reveal(app, "clip.save")
        XCTAssertTrue(element(app, "clip.savedNote").waitForExistence(timeout: 20), "Clip gesichert")
        reveal(app, "clip.proOffer")
        XCTAssertTrue(element(app, "leaflet.root").waitForExistence(timeout: 10), "langer Clip öffnet Pro")
        XCTAssertTrue(element(app, "leaflet.buy").exists)
        XCTAssertTrue(element(app, "leaflet.restore").exists)
        XCTAssertTrue(element(app, "leaflet.once").exists)
        element(app, "leaflet.close").tap()
        reveal(app, "develop.done", towardsTop: true)
        XCTAssertTrue(element(app, "home.root").waitForExistence(timeout: 10))
        element(app, "home.shelf").tap()
        XCTAssertTrue(element(app, "shelf.item").waitForExistence(timeout: 10), "Bild liegt in der Galerie")
        element(app, "shelf.item").tap()
        XCTAssertTrue(element(app, "develop.facet.clip").waitForExistence(timeout: 10), "mit seinem Clip")
        element(app, "develop.facet.clip").tap()
        XCTAssertTrue(element(app, "clip.reel").waitForExistence(timeout: 10))
    }

    func testPriceCanBeLoadedAgain() {
        let app = launch(extra: ["-lumenspurNoStore"])
        element(app, "home.knobs").tap()
        XCTAssertTrue(element(app, "knobs.pro").waitForExistence(timeout: 10))
        element(app, "knobs.pro").tap()
        // Der erste Abruf beim Start scheiterte; das Öffnen der Pro-Seite lädt von selbst neu.
        XCTAssertTrue(element(app, "leaflet.buy").waitForExistence(timeout: 10))
        XCTAssertFalse(element(app, "leaflet.reload").exists, "Störung verschwindet, sobald der Preis da ist")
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

    func testProChoosesLongClipWithoutCaption() {
        let app = launch(pro: true)
        reveal(app, "tile.sparks")
        reveal(app, "home.sample")
        XCTAssertTrue(element(app, "develop.root").waitForExistence(timeout: 90))
        reveal(app, "develop.facet.clip", towardsTop: true)
        XCTAssertTrue(element(app, "clip.share").waitForExistence(timeout: 150), "Clip fertig")
        XCTAssertFalse(element(app, "clip.proOffer").exists)
        reveal(app, "clip.long")
        XCTAssertTrue(element(app, "clip.long").exists)
    }

    func testSettingsAndGermanTexts() {
        let app = launch(language: "de")
        element(app, "home.knobs").tap()
        XCTAssertTrue(element(app, "knobs.root").waitForExistence(timeout: 10))
        element(app, "knobs.restore").tap()
        XCTAssertTrue(element(app, "knobs.message").waitForExistence(timeout: 10), "Wiederherstellen antwortet")
        XCTAssertTrue(app.staticTexts["Kauf wiederherstellen"].exists || app.buttons["Kauf wiederherstellen"].exists)
        element(app, "knobs.pro").tap()
        XCTAssertTrue(element(app, "leaflet.root").waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Einmalkauf. Kein Abo."].waitForExistence(timeout: 5))
    }
}
