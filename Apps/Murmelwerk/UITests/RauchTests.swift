import XCTest

/// UI-Rauchprobe: Level 1 bauen, Los, Ergebnis, Bezahlseite öffnen, Einstellungen öffnen.
/// Startet mit -murmelProbe (frischer Spielstand, stumm, ohne Werbe-SDK).
final class RauchTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func starten() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-murmelProbe", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        return app
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ kennung: String) -> XCUIElement {
        app.descendants(matching: .any)[kennung].firstMatch
    }

    @MainActor
    func testLevelEinsBauenUndLoesen() throws {
        let app = starten()
        XCTAssertTrue(element(app, "eingang.welten").waitForExistence(timeout: 15))
        element(app, "eingang.welten").tap()
        let level = element(app, "karte.level.w1-01")
        XCTAssertTrue(level.waitForExistence(timeout: 10))
        level.tap()

        let brett = element(app, "tisch.brett")
        XCTAssertTrue(brett.waitForExistence(timeout: 10))
        // Referenzlösung Level 1: Rampe bei (220, 270), eine Stufe nach links gedreht (Brett 360 × 600).
        element(app, "tisch.vorrat.0").tap()
        brett.coordinate(withNormalizedOffset: CGVector(dx: 220.0 / 360.0, dy: 1.0 - 270.0 / 600.0)).tap()
        XCTAssertEqual(brett.value as? String, "1", "Rampe liegt auf dem Brett")
        element(app, "tisch.drehen.links").tap()
        element(app, "tisch.los").tap()

        let urteil = element(app, "urteil.root")
        XCTAssertTrue(urteil.waitForExistence(timeout: 45), "Ergebnis erscheint")
        let sterne = Int(element(app, "urteil.sterne").value as? String ?? "0") ?? 0
        XCTAssertGreaterThanOrEqual(sterne, 1, "Level 1 gelöst")
        XCTAssertTrue(element(app, "urteil.weiter").exists)
    }

    @MainActor
    func testBezahlseiteAusDerWeltkarte() throws {
        let app = starten()
        XCTAssertTrue(element(app, "eingang.welten").waitForExistence(timeout: 15))
        element(app, "eingang.welten").tap()
        let karte = element(app, "karte.root")
        XCTAssertTrue(karte.waitForExistence(timeout: 10))
        let knopf = element(app, "karte.pro.2")
        var versuche = 0
        while !knopf.isHittable && versuche < 6 {
            app.swipeUp()
            versuche += 1
        }
        XCTAssertTrue(knopf.waitForExistence(timeout: 5))
        knopf.tap()
        XCTAssertTrue(element(app, "kasse.root").waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "kasse.kaufen").exists)
        XCTAssertTrue(element(app, "kasse.wiederherstellen").exists)
        XCTAssertTrue(element(app, "kasse.preis").exists)
    }

    @MainActor
    func testEinstellungenUndFreiesBauen() throws {
        let app = starten()
        XCTAssertTrue(element(app, "eingang.schrank").waitForExistence(timeout: 15))
        element(app, "eingang.schrank").tap()
        XCTAssertTrue(element(app, "schrank.ton").waitForExistence(timeout: 10))
        element(app, "schrank.fertig").tap()
        XCTAssertTrue(element(app, "eingang.wiese").waitForExistence(timeout: 10))
        element(app, "eingang.wiese").tap()
        XCTAssertTrue(element(app, "tisch.brett").waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "wiese.vorrat.0").exists)
    }
}
