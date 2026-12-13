import XCTest

/// UI-Rauchprobe: Level 1 bauen, Los, Ergebnis, Bezahlseite öffnen, Einstellungen öffnen.
/// Startet mit -murmelProbe (frischer Spielstand, stumm, ohne Werbe-SDK).
final class RauchTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Bahn ohne Pro-Teile (sechs Teile) und Bahn mit Förderband; beide auch in Tests/Fixtures/bahnpost.json.
    private let gratisBrief = "33j882ni4xch5aabmuwfrm4b6aa68fzi"
    private let proBrief = "32j5qdyh5es7e875"
    private let seite = "https://fuatapp.github.io/appsjedewoche-legal/murmelwerk/b.html#"

    @MainActor
    private func starten(_ mehr: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-murmelProbe", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + mehr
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
        XCTAssertFalse(app.buttons["wiese.versand"].firstMatch.isEnabled, "leere Bahn lässt sich nicht verschicken")
    }

    /// Knopf ins Bild holen (das Vorspiel scrollt auf kleinen Geräten) und tippen.
    @MainActor
    private func tippe(_ app: XCUIApplication, _ kennung: String) {
        let ziel = element(app, kennung)
        XCTAssertTrue(ziel.waitForExistence(timeout: 15), kennung)
        var versuche = 0
        while !ziel.isHittable && versuche < 4 {
            app.swipeUp()
            versuche += 1
        }
        ziel.tap()
    }

    /// Link öffnen → Vorspiel → weiterbauen → verschicken; die Bahn kommt vollständig an.
    @MainActor
    func testBahnPerLinkWeiterbauenUndZurueckschicken() throws {
        let app = starten(["-murmelPost", seite + gratisBrief])
        XCTAssertTrue(element(app, "vorspiel.titel").waitForExistence(timeout: 15))
        XCTAssertFalse(element(app, "vorspiel.pro").exists, "Bahn ohne Pro-Teile braucht kein Pro")
        tippe(app, "vorspiel.weiterbauen")
        XCTAssertTrue(element(app, "wiese.los").waitForExistence(timeout: 10))
        XCTAssertFalse(element(app, "vorspiel.root").exists)
        XCTAssertEqual(element(app, "tisch.brett").value as? String, "6", "alle sechs Teile liegen im Freien Bauen")
        element(app, "wiese.versand").tap()
        XCTAssertTrue(element(app, "versand.karte").waitForExistence(timeout: 20), "Karte gezeichnet")
        XCTAssertTrue(element(app, "versand.link").exists)
        XCTAssertTrue(element(app, "versand.bild").exists)
        element(app, "versand.fertig").tap()

        element(app, "wiese.regal").tap()
        XCTAssertTrue(element(app, "regal.leer").waitForExistence(timeout: 10))
        tippe(app, "regal.ablegen")
        XCTAssertTrue(element(app, "regal.fach").waitForExistence(timeout: 10))
        element(app, "regal.fach").tap()
        XCTAssertTrue(element(app, "vorspiel.titel").waitForExistence(timeout: 10), "Regalfach spielt vor")
    }

    /// Echter Aufruf über das URL-Schema; Bahn mit Förderband in der Gratisversion.
    @MainActor
    func testBahnMitProTeilGratisAbspielen() throws {
        let app = starten()
        XCTAssertTrue(element(app, "eingang.wiese").waitForExistence(timeout: 15))
        app.open(try XCTUnwrap(URL(string: "murmelwerk://bahn/" + proBrief)))
        XCTAssertTrue(element(app, "vorspiel.titel").waitForExistence(timeout: 20), "Link öffnet das Vorspiel")
        XCTAssertTrue(element(app, "vorspiel.abspielen").exists, "Abspielen geht ohne Pro")
        let auskunft = element(app, "vorspiel.pro")
        XCTAssertTrue(auskunft.waitForExistence(timeout: 10))
        XCTAssertTrue(auskunft.label.contains("Förderband"), auskunft.label)
        tippe(app, "vorspiel.kasse")
        XCTAssertTrue(element(app, "kasse.root").waitForExistence(timeout: 10))
        element(app, "kasse.schliessen").tap()
        tippe(app, "vorspiel.weiterbauen")
        XCTAssertTrue(element(app, "wiese.los").waitForExistence(timeout: 10))
        XCTAssertEqual(element(app, "tisch.brett").value as? String, "1", "ohne Förderband bleibt der Bogen")
    }

    /// Beschädigter Link: Auskunft statt Absturz, danach normal weiter.
    @MainActor
    func testKaputterLinkWirdErklaert() throws {
        let app = starten(["-murmelPost", seite + String(gratisBrief.dropLast(4))])
        XCTAssertTrue(element(app, "vorspiel.mangel").waitForExistence(timeout: 15))
        element(app, "vorspiel.ok").tap()
        XCTAssertTrue(element(app, "eingang.weiter").waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "eingang.weiter").isHittable)
    }
}
