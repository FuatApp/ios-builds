import XCTest

/// Smoke-Test: startet die echte App im Simulator und klickt die Kern-Flows durch.
/// Zweck: Runtime-Crashes (fehlende Umgebung, kaputte Navigation, endloser Spinner)
/// in CI fangen — es gibt keinen menschlichen Tester.
final class BelegtresorUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Hänger-Schutz: festes Zeitbudget je Test (greift mit -test-timeouts-enabled).
        executionTimeAllowance = 180
    }

    @MainActor
    func testOnboardingAddItemAndPaywall() throws {
        let app = XCUIApplication()
        // -uitest ⇒ in-memory Store + Onboarding zurückgesetzt (deterministisch).
        // Feste Sprache, damit die Label-Queries deterministisch sind.
        app.launchArguments += ["-uitest", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        // Systemdialoge (Mitteilungen u. a.) würden die UI blockieren: wegtippen.
        _ = addUIInterruptionMonitor(withDescription: "Systemdialog") { alert in
            for answer in ["Don’t Allow", "Don't Allow", "Nicht erlauben", "Allow", "Erlauben", "OK"]
            where alert.buttons[answer].exists {
                alert.buttons[answer].tap()
                return true
            }
            return false
        }
        app.launch()

        // 1. Onboarding durchtippen — sprachunabhängige Accessibility-IDs aus StudioKit.
        let next = app.buttons["onboarding.next"]
        var taps = 0
        while next.waitForExistence(timeout: 3), taps < 5 {
            next.tap()
            taps += 1
        }
        let start = app.buttons["onboarding.start"]
        if start.waitForExistence(timeout: 3) {
            start.tap()
        }

        // 2. Haupt-UI ist erreichbar (Navigations-Anker, App nicht gecrasht).
        XCTAssertTrue(app.navigationBars["Vault"].waitForExistence(timeout: 10),
                      "Tresor-Tab erscheint nicht — App hängt nach dem Onboarding.")

        // 3. Eintrag OHNE Foto anlegen.
        let addButton = app.buttons["vault.add"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5), "Add-Button fehlt.")
        addButton.tap()

        let nameField = app.textFields["add.name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5),
                      "Formular öffnet nicht (Produktname-Feld fehlt).")
        nameField.tap()
        nameField.typeText("Testgeraet")

        let save = app.buttons["add.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 3), "Sichern-Button fehlt.")
        XCTAssertTrue(save.isEnabled, "Sichern bleibt deaktiviert, obwohl der Name gefüllt ist.")
        save.tap()

        // 4. Zelle sichtbar.
        let cell = app.staticTexts["Testgeraet"]
        XCTAssertTrue(cell.waitForExistence(timeout: 10),
                      "Gespeicherter Eintrag erscheint nicht in der Liste.")

        // 5. Detail öffnen → PDF-Button (Pro) → Paywall erscheint (Free) mit Restore (3.1.2).
        cell.tap()
        let pdfButton = app.buttons["detail.pdf"]
        if !pdfButton.waitForExistence(timeout: 5) || !pdfButton.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(pdfButton.waitForExistence(timeout: 5), "PDF-Button fehlt im Detail.")
        pdfButton.tap()
        XCTAssertTrue(app.buttons["Restore"].waitForExistence(timeout: 10),
                      "Paywall erscheint nicht oder Restore-Button fehlt (3.1.2).")
    }
}
