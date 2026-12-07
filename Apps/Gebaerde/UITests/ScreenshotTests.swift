import XCTest

/// Store-Screenshots (EN + DE) mit Demo-Fortschritt (-fingraScreenshots) und synthetischer
/// Hand statt Kamera. Läuft nur im Workflow `fingra-screenshots` (-only-testing).
final class ScreenshotTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 600
    }

    @MainActor
    func testCaptureStoreScreenshots() throws {
        for (locale, language) in [("en-US", "en"), ("de-DE", "de")] {
            let app = XCUIApplication()
            app.launchArguments += [
                "-AppleLanguages", "(\(language))",
                "-AppleLocale", locale.replacingOccurrences(of: "-", with: "_"),
                "-fingraScreenshots", "-fingraSyntheticHands",
            ]
            app.launch()

            func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

            XCTAssertTrue(el("trail.root").waitForExistence(timeout: 15), "Lernpfad lädt nicht (\(locale))")
            sleep(1)
            snap(app, "\(locale)_01_trail")

            // Coach: erst Hinweis, dann Treffer, dann Referenzhand.
            el("trail.letter.D").tap()
            if el("practice.hint").waitForExistence(timeout: 6) {
                snap(app, "\(locale)_02_hint")
            }
            XCTAssertTrue(el("practice.confirmed").waitForExistence(timeout: 15))
            snap(app, "\(locale)_03_correct")
            el("practice.reference").tap()
            if el("reference.drawing").waitForExistence(timeout: 5) {
                sleep(1)
                snap(app, "\(locale)_04_reference")
                el("reference.done").tap()
            }
            el("practice.close").tap()

            // Buchstabieren.
            el("trail.spell").tap()
            XCTAssertTrue(el("spell.word.0").waitForExistence(timeout: 5))
            snap(app, "\(locale)_05_spell")
            el("spell.word.0").tap()
            if el("practice.hint").waitForExistence(timeout: 6) {
                snap(app, "\(locale)_06_spellCoach")
            }
            el("practice.close").tap()
            el("spell.close").tap()

            // Lesen.
            el("trail.read").tap()
            el("read.start").tap()
            sleep(2)
            snap(app, "\(locale)_07_read")
            el("read.close").tap()

            // Fortschritt.
            el("trail.journal").tap()
            XCTAssertTrue(el("journal.root").waitForExistence(timeout: 5))
            sleep(1)
            snap(app, "\(locale)_08_progress")
            el("journal.close").tap()

            // Paywall über einen gesperrten Buchstaben.
            app.swipeUp()
            el("trail.letter.K").tap()
            if el("pass.root").waitForExistence(timeout: 8) {
                sleep(2)
                snap(app, "\(locale)_09_paywall")
                el("pass.close").tap()
            }
            app.terminate()
        }
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
