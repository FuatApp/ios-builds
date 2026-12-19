import XCTest

/// Smoke-Test (§13.2): startet die echte App im Simulator und klickt die Kern-Flows durch.
/// Zweck: Runtime-Crashes (fehlende Umgebung, kaputte Navigation, endloser Spinner)
/// in CI fangen — es gibt keinen menschlichen Tester.
/// Deterministisch, keine Sleeps; nur stabile Accessibility-IDs
/// (`catch.add.species`, `catch.add.save`, `catch.list.reportButton`, `stats.yearPicker`).
final class SmokeTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Zeitbudget je Test: ein Hänger kostet höchstens diese Zeit, nicht die ganze CI-Laufzeit.
        executionTimeAllowance = 240
    }

    /// Systemabfragen (Kamera, Tracking, Mitteilungen) blockieren nie einen Test.
    /// Als @MainActor-Helfer statt in setUp, weil die XCUI-APIs unter Swift 6 MainActor-gebunden sind.
    @MainActor
    private func dismissSystemAlerts() {
        _ = addUIInterruptionMonitor(withDescription: "Systemabfrage") { alert in
            for label in ["Don’t Allow", "Don't Allow", "Ask App Not to Track", "Nicht erlauben",
                          "App bitten, nicht zu tracken", "OK", "Allow"] {
                let button = alert.buttons[label]
                if button.exists {
                    button.tap()
                    return true
                }
            }
            return false
        }
    }

    @MainActor
    func testOnboardingFirstCatchStatsAndPaywall() throws {
        dismissSystemAlerts()
        let app = XCUIApplication()
        // Feste Sprache, damit die Tab-Label-Queries deterministisch sind.
        // -uitest: Automation, das Werbe-SDK startet nie (JettyBoardRules.isAutomated).
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uitest"]
        app.launch()

        // 1. Onboarding durchtippen (stabile Accessibility-IDs aus StudioKit).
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

        // 2. Haupttab „Fänge" ist erreichbar.
        XCTAssertTrue(app.tabBars.buttons["Catches"].waitForExistence(timeout: 10),
                      "Fänge-Tab erscheint nicht — App hängt nach dem Onboarding.")

        // 3.+4. Gewässer „Vereinssee" ZUERST über den Gewässer-Tab anlegen (Sheet mit
        // regulärem TextField). Der Inline-Alert-Flow im Fang-Formular ist auf dem
        // iOS-26.4-CI-Simulator nicht automatisierbar (Alert-TextField nimmt keinen
        // Text an — 3× verifiziert); mit vorhandenem Gewässer erscheint er gar nicht
        // und AddEditCatchView wählt das einzige Gewässer automatisch vor.
        app.tabBars.buttons["Waters"].tap()
        let waterCTA = app.buttons["water.empty.cta"]
        if waterCTA.waitForExistence(timeout: 5) {
            waterCTA.tap()
        } else {
            XCTAssertTrue(app.buttons["water.list.add"].waitForExistence(timeout: 5),
                          "Gewässer-Plus-Button fehlt.")
            app.buttons["water.list.add"].tap()
        }
        let waterName = app.textFields["water.form.name"]
        XCTAssertTrue(waterName.waitForExistence(timeout: 5), "Gewässer-Namensfeld fehlt.")
        waterName.tap()
        // CI-Simulator vergibt den Fokus manchmal erst beim zweiten Tippen (Lauf 49432766661).
        for _ in 0..<3 where (waterName.value(forKey: "hasKeyboardFocus") as? Bool) != true {
            sleep(1)
            waterName.tap()
        }
        waterName.typeText("Vereinssee")
        XCTAssertTrue((waterName.value as? String)?.contains("Vereinssee") == true,
                      "Gewässer-Namensfeld nimmt keinen Text an.")
        app.buttons["water.form.save"].tap()
        // Schlanke Abfrage über den Zeilentext: `descendants(matching: .any)` lief in CI-Lauf
        // 50513119553 in „Timed out while evaluating UI query“, obwohl die Zeile laut Video sichtbar war.
        XCTAssertTrue(app.staticTexts["Vereinssee"].firstMatch.waitForExistence(timeout: 10),
                      "Angelegtes Gewässer erscheint nicht in der Liste.")

        // Zurück zu den Fängen → Add-Sheet öffnen (kein Alert mehr, Gewässer existiert).
        app.tabBars.buttons["Catches"].tap()
        let emptyCTA = app.buttons["catch.empty.cta"]
        if emptyCTA.waitForExistence(timeout: 5) {
            emptyCTA.tap()
        } else {
            XCTAssertTrue(app.buttons["catch.list.add"].waitForExistence(timeout: 5),
                          "Weder Empty-State-Button noch Plus-Button gefunden.")
            app.buttons["catch.list.add"].tap()
        }

        // 5. Art-Chip „Hecht" (EN: Pike) tippen → füllt das Pflichtfeld.
        let speciesField = app.textFields["catch.add.species"]
        XCTAssertTrue(speciesField.waitForExistence(timeout: 5),
                      "Fischart-Feld (catch.add.species) fehlt im Add-Sheet.")
        XCTAssertTrue(app.buttons["catch.add.chip.pike"].waitForExistence(timeout: 5),
                      "Arten-Chip Hecht/Pike fehlt.")
        // Nach dem Alert-Save re-rendert das Formular (Gewässer-Zeile + Regel-Hinweis);
        // element.tap() scheitert dann an einem stale Snapshot ("No matches found for
        // Identity Binding"). Erst settlen lassen, dann frisch aufgelöst per Koordinate
        // tippen — coordinate.tap() löst das Element nicht erneut auf.
        sleep(1)
        let pikeChip = app.buttons["catch.add.chip.pike"].firstMatch
        XCTAssertTrue(pikeChip.waitForExistence(timeout: 3), "Arten-Chip Hecht/Pike verschwunden.")
        pikeChip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        // 6. Sichern → Zelle „Hecht/Pike" erscheint in der Liste.
        let save = app.buttons["catch.add.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 3), "Sichern-Button fehlt.")
        // Enable-Zustand kann einen UI-Tick nach dem Chip-Tap kommen — kurz pollen.
        var saveEnabled = save.isEnabled
        for _ in 0..<5 where !saveEnabled {
            sleep(1)
            saveEnabled = save.isEnabled
        }
        XCTAssertTrue(saveEnabled,
                      "Sichern bleibt trotz Art + Gewässer deaktiviert.")
        save.tap()
        let row = app.descendants(matching: .any)["catch.row"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10),
                      "Gespeicherter Fang erscheint nicht in der Liste.")

        // 7. Tab „Ausflüge" (B1): Schneidertag mit 1 Tap — nutzt das in Schritt 4
        //    angelegte Gewässer (lastWaterID wurde beim Fang-Speichern gesetzt).
        app.tabBars.buttons["Trips"].tap()
        let quickBlank = app.buttons["trip.list.quickBlank"]
        XCTAssertTrue(quickBlank.waitForExistence(timeout: 5),
                      "Schneidertag-Button (trip.list.quickBlank) fehlt.")
        quickBlank.tap()
        let tripRow = app.descendants(matching: .any)["trip.row"].firstMatch
        XCTAssertTrue(tripRow.waitForExistence(timeout: 10),
                      "Schneidertag erscheint nicht in der Ausflugs-Liste.")

        // 8. Tab „Statistik" → Zusammenfassung rendert (inkl. Jahres-Picker + Trip-Karte).
        app.tabBars.buttons["Statistics"].tap()
        let summary = app.descendants(matching: .any)["stats.summary"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 10),
                      "Statistik rendert nicht (stats.summary fehlt).")
        XCTAssertTrue(app.descendants(matching: .any)["stats.yearPicker"].firstMatch.exists,
                      "Jahres-Picker (stats.yearPicker) fehlt.")
        XCTAssertTrue(app.descendants(matching: .any)["stats.trips"].firstMatch
            .waitForExistence(timeout: 5),
                      "Ausflug-Karte (stats.trips) fehlt trotz angelegtem Trip.")

        // 9. Toolbar „Fangliste" als Free → Paywall mit Restore-Button (3.1.2).
        app.tabBars.buttons["Catches"].tap()
        let report = app.buttons["catch.list.reportButton"]
        XCTAssertTrue(report.waitForExistence(timeout: 5), "Fangliste-Button fehlt.")
        report.tap()
        XCTAssertTrue(app.buttons["Restore"].waitForExistence(timeout: 10),
                      "Paywall erscheint nicht oder Restore-Button fehlt (3.1.2).")

        // Paywall wieder schließen (best effort — der Test-Kern ist oben abgesichert).
        app.swipeDown()
    }

    // MARK: - Werbung (ab 1.2)

    /// Startet hinter dem Onboarding. `-fbJettyDummy` zeigt den Werbeplatz als Attrappe ohne SDK.
    @MainActor
    private func launchForAds(_ extra: [String]) -> XCUIApplication {
        dismissSystemAlerts()
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                                "-studio.onboarding.completed", "YES",
                                "-uitest", "-fbJettyDummy"] + extra
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Catches"].waitForExistence(timeout: 10),
                      "Fänge-Tab erscheint nicht.")
        return app
    }

    /// Sheet sicher schließen: `swipeDown()` scrollt in langen Sheets oft nur den Inhalt,
    /// darum zusätzlich vom oberen Sheet-Rand nach unten ziehen, bis der Marker weg ist.
    @MainActor
    private func closeSheet(_ app: XCUIApplication, marker: XCUIElement) {
        for _ in 0..<3 where marker.exists {
            let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
            let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))
            top.press(forDuration: 0.1, thenDragTo: bottom)
            _ = marker.waitForNonExistence(timeout: 3)
        }
        XCTAssertFalse(marker.exists, "Sheet ließ sich nicht schließen.")
    }

    @MainActor
    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor
    func testFreeVersionShowsAdSpaceButNotInPaywall() throws {
        let app = launchForAds([])

        // Gratis: zuerst der Hinweis am Werbeplatz (nur „Weiter“, keine eigene Wahl), danach der Platz.
        XCTAssertTrue(any(app, "jetty.strip").waitForExistence(timeout: 10),
                      "Werbeplatz (Hinweis) fehlt in der Gratisversion.")
        // Ab 1.3 fragt iOS in der echten App gleich beim Start. Unter UI-Test nie: kein Systemdialog,
        // der Hinweis bleibt stehen (der Start-Aufruf darf ihn nicht still wegräumen).
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertFalse(springboard.alerts.firstMatch.waitForExistence(timeout: 2),
                       "Tracking-Dialog unter UI-Test.")
        XCTAssertTrue(app.buttons["jetty.notice.next"].exists, "Hinweis wurde ohne Antwort weggeräumt.")
        XCTAssertFalse(app.buttons["jetty.ask.no"].exists, "Eigene Ja/Nein-Frage vor ATT ist entfernt.")
        app.buttons["jetty.notice.next"].tap()
        XCTAssertTrue(any(app, "jetty.banner").waitForExistence(timeout: 10),
                      "Werbeplatz nach der Antwort fehlt.")

        // Paywall offen: kein Werbeplatz.
        app.buttons["catch.list.reportButton"].tap()
        XCTAssertTrue(app.buttons["Restore"].waitForExistence(timeout: 10), "Paywall erscheint nicht.")
        XCTAssertFalse(any(app, "jetty.banner").exists, "Werbeplatz trotz offener Paywall.")
        XCTAssertFalse(any(app, "jetty.strip").exists, "Werbehinweis trotz offener Paywall.")
        closeSheet(app, marker: app.buttons["Restore"])

        // Statistik zeigt den Platz ebenfalls; Einstellungen zeigen den iOS-Tracking-Stand.
        app.tabBars.buttons["Statistics"].tap()
        XCTAssertTrue(any(app, "jetty.banner").waitForExistence(timeout: 10),
                      "Werbeplatz in der Statistik fehlt.")
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(any(app, "jetty.settings.tracking").waitForExistence(timeout: 10),
                      "Tracking-Stand in den Einstellungen fehlt.")
        // Die Liste rendert lazy: Knopf kann unterhalb des sichtbaren Bereichs liegen.
        let openSettings = any(app, "jetty.settings.open")
        if !openSettings.waitForExistence(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(openSettings.waitForExistence(timeout: 5), "Weg in die iOS-Einstellungen fehlt.")
    }

    @MainActor
    func testFullVersionHasNoAdSpace() throws {
        let app = launchForAds(["-fbProUnlocked"])

        XCTAssertFalse(any(app, "jetty.strip").waitForExistence(timeout: 4),
                       "Werbeplatz trotz Vollversion (Fänge).")
        XCTAssertFalse(any(app, "jetty.banner").exists, "Banner trotz Vollversion (Fänge).")
        app.tabBars.buttons["Statistics"].tap()
        XCTAssertFalse(any(app, "jetty.strip").waitForExistence(timeout: 3),
                       "Werbeplatz trotz Vollversion (Statistik).")
        app.tabBars.buttons["Settings"].tap()
        XCTAssertFalse(any(app, "jetty.settings.tracking").waitForExistence(timeout: 3),
                       "Werbe-Schalter trotz Vollversion.")
    }
}
