import XCTest

/// Erzeugt die Store-Screenshots (EN + DE) mit Demo-Daten (`-uiScreenshots`).
/// Läuft NUR im `fangbuch-screenshots`-Workflow (-only-testing), nicht in der normalen CI.
/// Die Kamera wird NIE geöffnet — Demo-Fotos sind generierte Platzhalter-JPEGs.
final class ScreenshotTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Zeitbudget: zwei Sprachen mit Demo-Daten, deshalb großzügiger als die Smoke-Tests.
        executionTimeAllowance = 600
    }

    @MainActor
    private func dismissSystemAlerts() {
        _ = addUIInterruptionMonitor(withDescription: "Systemabfrage") { alert in
            let button = alert.buttons.element(boundBy: 0)
            guard button.exists else { return false }
            button.tap()
            return true
        }
    }

    @MainActor
    func testCaptureStoreScreenshots() throws {
        dismissSystemAlerts()
        for (locale, language) in [("en-US", "en"), ("de-DE", "de")] {
            let app = XCUIApplication()
            app.launchArguments += [
                "-AppleLanguages", "(\(language))",
                "-AppleLocale", locale.replacingOccurrences(of: "-", with: "_"),
                "-uiScreenshots",
                "-studio.onboarding.completed", "YES",
            ]
            app.launch()

            // 1. Fang-Liste mit Demo-Saison (Monatsgruppen, Maße, Thumbnails).
            let firstRow = app.descendants(matching: .any)["catch.row"].firstMatch
            XCTAssertTrue(firstRow.waitForExistence(timeout: 15),
                          "Demo-Fänge laden nicht (\(locale)).")
            snap(app, "\(locale)_02_catches")

            // 2. Statistik (Zusammenfassung + Charts) — Haupt-Screenshot neben dem PDF.
            //    Tab-Reihenfolge seit B1: 0 Fänge · 1 Ausflüge · 2 Gewässer · 3 Statistik · 4 Einstellungen.
            app.tabBars.buttons.element(boundBy: 3).tap()
            let summary = app.descendants(matching: .any)["stats.summary"].firstMatch
            XCTAssertTrue(summary.waitForExistence(timeout: 10),
                          "Statistik rendert nicht (\(locale)).")
            sleep(1)
            snap(app, "\(locale)_01_stats")

            // 3. Ausflüge (B1: Erfolgsquote/Schneidertage in den Demo-Daten).
            app.tabBars.buttons.element(boundBy: 1).tap()
            let tripRow = app.descendants(matching: .any)["trip.row"].firstMatch
            if tripRow.waitForExistence(timeout: 10) {
                snap(app, "\(locale)_07_trips")
            }

            // 4. Gewässer-Liste + Detail mit Regeln-Sektion + „Meine Regeln"-Card.
            app.tabBars.buttons.element(boundBy: 2).tap()
            let waterRow = app.descendants(matching: .any)["water.row"].firstMatch
            if waterRow.waitForExistence(timeout: 10) {
                snap(app, "\(locale)_04_waters")
                waterRow.tap()
                sleep(1)
                snap(app, "\(locale)_05_waterDetail")
                app.navigationBars.buttons.element(boundBy: 0).tap()
            }

            // 5. Add-Sheet (30-Sekunden-Erfassung mit Arten-Chips).
            app.tabBars.buttons.element(boundBy: 0).tap()
            let add = app.buttons["catch.list.add"].firstMatch
            if add.waitForExistence(timeout: 5) {
                add.tap()
                let speciesField = app.textFields["catch.add.species"].firstMatch
                if speciesField.waitForExistence(timeout: 5) {
                    sleep(1)
                    snap(app, "\(locale)_03_add")
                }
                // Add-Sheet wieder schließen, sonst verdeckt es die Fangliste.
                app.swipeDown(velocity: .fast)
                sleep(1)
            }

            // 6. Paywall über den Fanglisten-Export (Free) — Abo-Review-Screenshot (2.1(b)).
            let report = app.buttons["catch.list.reportButton"]
            if report.waitForExistence(timeout: 5) {
                report.tap()
                sleep(2)
                snap(app, "\(locale)_06_paywall")
                app.swipeDown(velocity: .fast)
                sleep(1)
            }

            app.terminate()
        }
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
