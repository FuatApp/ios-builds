import XCTest

/// Smoke-Test: startet die echte App im Simulator und klickt die Kern-Flows durch.
/// Zweck: Runtime-Crashes (fehlende Umgebung, kaputte Navigation, endloser Spinner)
/// in CI fangen — es gibt keinen menschlichen Tester.
final class ShelfUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Hänger-Schutz: festes Zeitbudget je Test (greift mit -test-timeouts-enabled in CI).
        executionTimeAllowance = 240
        // Systemabfragen (Kamera, Mitteilungen, Tracking …) würden die UI blockieren: immer ablehnen.
        _ = addUIInterruptionMonitor(withDescription: "System alert") { alert in
            let labels = ["Ask App Not to Track", "App bitten, nicht zu tracken", "Don’t Allow", "Don't Allow",
                          "Nicht erlauben", "Not Now", "Später", "OK"]
            for label in labels where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
    }

    /// `-uitest` hält Werbe-SDK und Review-Abfrage aus dem Testlauf heraus.
    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        // Feste Sprache, damit die Label-Queries deterministisch sind.
        app.launchArguments += ["-uitest", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + extra
        app.launch()
        return app
    }

    @MainActor
    private func any(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    @MainActor
    func testOnboardingLibraryAndPaywall() throws {
        let app = launch()

        // 1. Onboarding durchtippen (nur beim ersten Start des Simulators vorhanden).
        let next = app.buttons["Next"]
        var taps = 0
        while next.waitForExistence(timeout: 3), taps < 5 {
            next.tap()
            taps += 1
        }
        let start = app.buttons["Get started"]
        if start.waitForExistence(timeout: 3) {
            start.tap()
        }

        // 2. Haupt-UI ist erreichbar.
        XCTAssertTrue(app.tabBars.buttons["Library"].waitForExistence(timeout: 10),
                      "Library-Tab erscheint nicht — App hängt nach dem Onboarding.")

        // 3. Stats-Tab rendert (Nav-Titel als robuster Anker; LabeledContent fasst
        //    Label+Wert zu einem Element zusammen, exakte Text-Matches sind fragil).
        app.tabBars.buttons["Stats"].tap()
        XCTAssertTrue(app.navigationBars["Stats"].waitForExistence(timeout: 10),
                      "Statistik-Screen rendert nicht.")

        // 4. Paywall öffnet und zeigt die 3.1.2-Pflichtelemente (Restore ist immer da,
        //    auch wenn Produkte mangels StoreKit-Umgebung nicht laden).
        app.tabBars.buttons["Settings"].tap()
        let unlock = app.buttons["Unlock Pro"].firstMatch
        if unlock.waitForExistence(timeout: 5) {
            unlock.tap()
        } else {
            let unlockText = app.staticTexts["Unlock Pro"].firstMatch
            XCTAssertTrue(unlockText.waitForExistence(timeout: 5), "Unlock-Pro-Eintrag fehlt in Settings.")
            unlockText.tap()
        }
        XCTAssertTrue(app.buttons["Restore"].waitForExistence(timeout: 10),
                      "Paywall erscheint nicht oder Restore-Button fehlt (3.1.2).")
    }

    /// Gratisversion: Vorsatzblatt mit genau einem Knopf „Weiter“ (keine Ja/Nein-Wahl), danach Werbeplatz in
    /// Bibliothek und Statistik, in den Einstellungen der iOS-Stand + Knopf in die iOS-Einstellungen,
    /// aber nie in der Paywall. `-uitestMargin` zeigt den Platz ohne SDK und ohne iOS-Dialog.
    @MainActor
    func testFreeTierShowsAdSpaceButNeverInPaywall() throws {
        let app = launch(["-uitestMargin", "-studio.onboarding.completed", "YES"])

        XCTAssertTrue(app.tabBars.buttons["Library"].waitForExistence(timeout: 15))
        let next = app.buttons["margin.flyleaf.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 10), "Vorsatzblatt fehlt in der Gratisversion")
        XCTAssertFalse(app.buttons["margin.consent.contextual"].exists, "Alte Ja/Nein-Wahl noch da")
        XCTAssertFalse(app.buttons["margin.consent.personalized"].exists, "Alte Ja/Nein-Wahl noch da")
        next.tap()
        XCTAssertTrue(any(app, "margin.placeholder").waitForExistence(timeout: 5),
                      "Werbeplatz fehlt nach der Antwort (Bibliothek)")

        app.tabBars.buttons["Stats"].tap()
        XCTAssertTrue(app.navigationBars["Stats"].waitForExistence(timeout: 10))
        XCTAssertTrue(any(app, "margin.placeholder").waitForExistence(timeout: 5),
                      "Werbeplatz fehlt in der Statistik")

        let locked = app.buttons["stats.detail.locked"]
        if !locked.isHittable { app.swipeUp() }
        XCTAssertTrue(locked.waitForExistence(timeout: 5))
        locked.tap()
        XCTAssertTrue(app.buttons["Restore"].waitForExistence(timeout: 10), "Paywall öffnet nicht")
        XCTAssertFalse(any(app, "margin.placeholder").exists, "Werbung in der Paywall")
        XCTAssertFalse(any(app, "margin.slot").exists, "Vorsatzblatt in der Paywall")
        app.swipeDown(velocity: .fast)

        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(any(app, "settings.margin.idAccess").waitForExistence(timeout: 10),
                      "iOS-Stand der Werbe-ID fehlt in den Einstellungen")
        XCTAssertTrue(any(app, "settings.margin.openSystem").exists, "Knopf in die iOS-Einstellungen fehlt")
        XCTAssertFalse(app.switches["settings.margin.personalized"].exists, "Alter App-Schalter noch da")
    }

    /// Vollversion (wie nach Kauf oder Wiederherstellen): weder Werbeplatz noch Werbe-Einstellungen.
    @MainActor
    func testFullVersionHasNoAdSpace() throws {
        let app = launch(["-uitestMargin", "-uitestOwnsPro", "-studio.onboarding.completed", "YES"])

        XCTAssertTrue(app.tabBars.buttons["Library"].waitForExistence(timeout: 15))
        XCTAssertFalse(any(app, "margin.slot").waitForExistence(timeout: 3), "Vorsatzblatt trotz Pro")
        XCTAssertFalse(any(app, "margin.placeholder").exists, "Werbeplatz trotz Pro")

        app.tabBars.buttons["Stats"].tap()
        XCTAssertTrue(app.navigationBars["Stats"].waitForExistence(timeout: 10))
        XCTAssertFalse(any(app, "margin.slot").exists)
        XCTAssertFalse(any(app, "margin.placeholder").exists)

        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        XCTAssertFalse(any(app, "settings.margin.idAccess").exists, "Werbe-Einstellungen trotz Pro")
        XCTAssertFalse(any(app, "settings.margin.openSystem").exists, "Werbe-Einstellungen trotz Pro")
    }
}
