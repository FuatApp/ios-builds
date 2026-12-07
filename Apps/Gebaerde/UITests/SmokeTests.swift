import XCTest

/// Klickt die Kern-Abläufe im Simulator durch. Die Kamera ist durch synthetische Handpunkte
/// ersetzt (-fingraSyntheticHands): erst eine falsche Form (Hinweis), dann die richtige (Treffer).
final class SmokeTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 240
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-fingraUITest", "-fingraSyntheticHands",
                                "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        return app
    }

    @MainActor
    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor
    private func tap(_ app: XCUIApplication, _ id: String, timeout: TimeInterval = 10) {
        let e = el(app, id)
        XCTAssertTrue(e.waitForExistence(timeout: timeout), "\(id) fehlt")
        e.tap()
    }

    @MainActor
    private func confirmCurrentLetter(_ app: XCUIApplication) {
        XCTAssertTrue(el(app, "practice.confirmed").waitForExistence(timeout: 15),
                      "Coach bestätigt die synthetische Hand nicht")
    }

    @MainActor
    func testOnboardingPracticePaywallAndTools() throws {
        let app = launch()

        // Onboarding: drei Schritte, keine Paywall.
        tap(app, "welcome.next")
        tap(app, "welcome.next")
        tap(app, "welcome.alphabet.asl")
        XCTAssertFalse(el(app, "pass.root").exists, "Paywall im Onboarding ist verboten")
        tap(app, "welcome.start")

        // Station 1: A, B, C mit dem Coach. Erst Hinweis, dann Treffer.
        tap(app, "trail.letter.A")
        XCTAssertTrue(el(app, "practice.root").waitForExistence(timeout: 10))
        _ = el(app, "practice.hint").waitForExistence(timeout: 5)
        confirmCurrentLetter(app)
        tap(app, "practice.next")
        confirmCurrentLetter(app)
        tap(app, "practice.next")
        confirmCurrentLetter(app)

        // Nach dem dritten Erfolg genau einmal die Paywall, mit allen Pflichtangaben.
        XCTAssertTrue(el(app, "pass.root").waitForExistence(timeout: 10), "Paywall nach erstem Erfolg fehlt")
        XCTAssertTrue(el(app, "pass.close").exists)
        XCTAssertTrue(el(app, "pass.restore").exists)
        XCTAssertTrue(el(app, "pass.terms").exists)
        XCTAssertTrue(el(app, "pass.privacy").exists)
        tap(app, "pass.close")

        tap(app, "practice.next")
        tap(app, "practice.done")

        // Buchstabieren: freies Wort startet den Coach.
        tap(app, "trail.spell")
        tap(app, "spell.word.0")
        confirmCurrentLetter(app)
        tap(app, "practice.close")
        tap(app, "spell.close")

        // Lesen: Wort abspielen, Antwort tippen, Ergebnis.
        tap(app, "trail.read")
        tap(app, "read.start")
        let answer = el(app, "read.answer")
        XCTAssertTrue(answer.waitForExistence(timeout: 20), "Lese-Training endet nicht")
        answer.tap()
        answer.typeText("XYZ")
        tap(app, "read.check")
        XCTAssertTrue(el(app, "read.result").waitForExistence(timeout: 5))
        tap(app, "read.close")

        // Kalibrierung mit flacher Hand.
        tap(app, "trail.calibrate")
        XCTAssertTrue(el(app, "calibrate.finished").waitForExistence(timeout: 15), "Kalibrierung schließt nicht ab")
        tap(app, "calibrate.done")

        // Fortschritt und Einstellungen.
        tap(app, "trail.journal")
        XCTAssertTrue(el(app, "journal.root").waitForExistence(timeout: 5))
        tap(app, "journal.close")
        tap(app, "trail.settings")
        // Abschnitt 4 der Form: Listen legen Zellen außerhalb des Bildes nicht an.
        if !el(app, "prefs.privacy").waitForExistence(timeout: 3) {
            app.swipeUp()
        }
        XCTAssertTrue(el(app, "prefs.privacy").waitForExistence(timeout: 5))
        tap(app, "prefs.close")

        // Gesperrter Buchstabe öffnet die Paywall, nicht den Coach.
        app.swipeUp()
        tap(app, "trail.letter.K")
        XCTAssertTrue(el(app, "pass.root").waitForExistence(timeout: 10))
        tap(app, "pass.close")
        XCTAssertTrue(el(app, "trail.root").waitForExistence(timeout: 5))
    }

    @MainActor
    func testGermanLaunchShowsDGS() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-fingraUITest", "-fingraSyntheticHands",
                                "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        tap(app, "welcome.next")
        tap(app, "welcome.next")
        tap(app, "welcome.start")
        // DGS ist voreingestellt; unsichere Buchstaben (F) sind verborgen.
        XCTAssertTrue(el(app, "trail.letter.A").waitForExistence(timeout: 10))
        XCTAssertFalse(el(app, "trail.letter.F").exists, "DGS-F ist unbestätigt und muss verborgen sein")
        XCTAssertTrue(el(app, "trail.letter.G").exists)
    }

    @MainActor
    private func launchAdCheck(pro: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        // -fingraAdSlot: sichtbarer Platzhalter am Bannerplatz, OHNE Werbe-SDK (CI baut ohne LevelPlay).
        app.launchArguments += ["-fingraUITest", "-fingraSyntheticHands", "-fingraAdSlot",
                                "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if pro { app.launchArguments.append("-fingraProPreview") }
        app.launch()
        tap(app, "welcome.next")
        tap(app, "welcome.next")
        tap(app, "welcome.alphabet.asl")
        tap(app, "welcome.start")
        XCTAssertTrue(el(app, "trail.root").waitForExistence(timeout: 10))
        return app
    }

    /// Gratisversion: Info-Karte mit „Weiter“, dann Banner NUR auf der Startseite; nie in der Kamera-Übung oder Paywall.
    @MainActor
    func testFreeVersionShowsAdSpaceOnlyOnHome() throws {
        let app = launchAdCheck(pro: false)
        XCTAssertTrue(el(app, "placard.shelf").waitForExistence(timeout: 10), "Werbe-Info-Karte fehlt auf der Startseite")
        XCTAssertFalse(el(app, "placard.ask.plain").exists, "Keine eigene Vorfrage vor ATT (5.1.1(iv))")
        tap(app, "placard.info.next")
        XCTAssertTrue(el(app, "placard.banner").waitForExistence(timeout: 5), "Bannerplatz fehlt nach „Weiter“")

        tap(app, "trail.letter.A")
        XCTAssertTrue(el(app, "practice.root").waitForExistence(timeout: 10))
        XCTAssertFalse(el(app, "placard.banner").exists, "Werbung in der Kamera-Übung ist verboten")
        tap(app, "practice.close")
        XCTAssertTrue(el(app, "placard.banner").waitForExistence(timeout: 5))

        app.swipeUp()
        tap(app, "trail.letter.K")
        XCTAssertTrue(el(app, "pass.root").waitForExistence(timeout: 10))
        XCTAssertFalse(el(app, "placard.banner").exists, "Werbung in der Paywall ist verboten")
        tap(app, "pass.close")

        tap(app, "trail.settings")
        if !el(app, "prefs.placard.tailored").waitForExistence(timeout: 3) {
            app.swipeUp()
        }
        XCTAssertTrue(el(app, "prefs.placard.tailored").waitForExistence(timeout: 5), "Werbe-Status fehlt")
        tap(app, "prefs.close")
    }

    /// Pro: kein Werbeplatz, keine Info-Karte, kein Werbe-Status.
    @MainActor
    func testProVersionHasNoAdSpace() throws {
        let app = launchAdCheck(pro: true)
        XCTAssertFalse(el(app, "placard.shelf").waitForExistence(timeout: 3), "Pro darf keine Werbe-Info-Karte sehen")
        XCTAssertFalse(el(app, "placard.banner").exists, "Pro darf keinen Bannerplatz sehen")
        tap(app, "trail.settings")
        XCTAssertTrue(el(app, "prefs.root").waitForExistence(timeout: 5))
        XCTAssertFalse(el(app, "prefs.placard.tailored").exists, "Pro darf keinen Werbe-Status sehen")
    }
}
