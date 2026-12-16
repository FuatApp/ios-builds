import XCTest

/// Smoke-Test (Portfolio-Muster): startet die echte App im Simulator und klickt die
/// Kern-Flows durch. Zweck: Runtime-Crashes (fehlende Umgebung, kaputte Navigation)
/// in CI fangen — es gibt keinen menschlichen Tester.
///
/// Der Kamera-Scanner wird im Simulator NICHT getestet (VisionKit nicht verfügbar
/// → Scan-Button ist dort korrekt ausgeblendet; genau das ist erwartetes Verhalten).
final class SmokeTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Zeitbudget je Test (greift mit -test-timeouts-enabled YES): ein Hänger bricht hier ab.
        executionTimeAllowance = 240
    }

    /// Systemabfragen (Mitteilungen, Tracking) wegklicken, sonst blockieren sie den nächsten Tap.
    /// MainActor-gebunden (Swift 6), deshalb hier statt in setUp.
    @MainActor
    private func systemabfragenAbfangen() {
        addUIInterruptionMonitor(withDescription: "Systemabfragen") { alert in
            for titel in ["Ask App Not to Track", "Don’t Allow", "Don't Allow", "Allow", "OK",
                          "App bitten, kein Tracking durchzuführen", "Nicht erlauben", "Erlauben", "Ok"] {
                let knopf = alert.buttons[titel]
                if knopf.exists { knopf.tap(); return true }
            }
            return false
        }
    }

    @MainActor
    func testOnboardingAnlageBerichtUndPaywalls() throws {
        systemabfragenAbfangen()
        let app = XCUIApplication()
        // -uitest ⇒ in-memory Store + Onboarding zurückgesetzt (deterministisch).
        // Feste Sprache, damit die Label-Queries deterministisch sind.
        app.launchArguments += ["-uitest", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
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

        // 2. Check-Tab erreichbar (App nicht gecrasht) → leere Liste → Abrechnung anlegen.
        XCTAssertTrue(app.tabBars.buttons["Check"].waitForExistence(timeout: 10),
                      "Check-Tab erscheint nicht — App hängt nach dem Onboarding.")

        let cta = app.buttons["pruefen.empty.cta"]
        XCTAssertTrue(cta.waitForExistence(timeout: 5), "Empty-State-CTA fehlt.")
        cta.tap()

        let titelField = app.textFields["form.titel"]
        XCTAssertTrue(titelField.waitForExistence(timeout: 5),
                      "Formular öffnet nicht (Titelfeld form.titel fehlt).")
        titelField.tap()
        titelField.typeText("Musterstrasse 12")

        let flaecheField = app.textFields["form.wohnflaeche"]
        XCTAssertTrue(flaecheField.waitForExistence(timeout: 3), "Wohnflächen-Feld fehlt.")
        flaecheField.tap()
        flaecheField.typeText("70")

        let save = app.buttons["form.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 3), "Sichern-Button fehlt.")
        XCTAssertTrue(save.isEnabled, "Sichern bleibt deaktiviert, obwohl das Formular gefüllt ist.")
        save.tap()

        // 3. Abrechnung erscheint in der Liste → Detail öffnen.
        // NavigationLinks je nach iOS-Version Button oder Cell → typ-agnostisch suchen.
        let row = app.descendants(matching: .any)["pruefen.row"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10),
                      "Gespeicherte Abrechnung erscheint nicht in der Liste.")

        // 3b. Free-Limit-Paywall über den TOOLBAR-Button (anderer Trigger-Pfad als
        // der List-CTA — isoliert, ob die Paywall app-weit oder nur im Bericht klemmt).
        let addToolbar = app.buttons["pruefen.add"]
        XCTAssertTrue(addToolbar.waitForExistence(timeout: 5), "Plus-Button fehlt.")
        addToolbar.tap()
        let restoreFrueh = app.buttons["Restore"]
        XCTAssertTrue(restoreFrueh.waitForExistence(timeout: 10),
                      "Free-Limit-Paywall erscheint nicht über den Toolbar-Plus-Button.")
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Liste nach Paywall-Dismiss weg.")

        row.tap()

        // 4. Position anlegen: Katalog-Picker → Grundsteuer → Betrag → Sichern.
        let addPosition = app.buttons["detail.position.add"]
        XCTAssertTrue(addPosition.waitForExistence(timeout: 5), "Position-hinzufügen fehlt.")
        addPosition.tap()

        let kategorieButton = app.buttons["position.kategorie"]
        XCTAssertTrue(kategorieButton.waitForExistence(timeout: 5), "Kategorie-Button fehlt.")
        kategorieButton.tap()

        let grundsteuer = app.buttons["katalog.pick.grundsteuer"]
        XCTAssertTrue(grundsteuer.waitForExistence(timeout: 5),
                      "Katalog-Picker zeigt Grundsteuer nicht.")
        grundsteuer.tap()

        let betragField = app.textFields["position.mieteranteil"]
        XCTAssertTrue(betragField.waitForExistence(timeout: 5), "Betragsfeld fehlt.")
        betragField.tap()
        betragField.typeText("158")

        let savePosition = app.buttons["position.save"]
        if !savePosition.isHittable { app.swipeUp() }
        XCTAssertTrue(savePosition.waitForExistence(timeout: 3), "Position-Sichern fehlt.")
        XCTAssertTrue(savePosition.isEnabled,
                      "Position-Sichern bleibt deaktiviert (Kategorie + Betrag gesetzt).")
        savePosition.tap()

        // WICHTIG: Erst weiter, wenn das Editor-Sheet KOMPLETT weg ist. Wer in die
        // Dismiss-Animation hinein pusht, bekommt eine touch-taube Ziel-View
        // (Buttons hittable, Actions feuern nie — CI-Befund Lauf 1-4).
        let sheetWeg = NSPredicate(format: "exists == false")
        let e = expectation(for: sheetWeg, evaluatedWith: savePosition)
        wait(for: [e], timeout: 10)
        XCTAssertTrue(addPosition.waitForExistence(timeout: 5),
                      "Detail-View nicht wieder aktiv nach Editor-Sheet.")

        // 5. Prüfbericht öffnen: Formal-Check (FREE) sichtbar, Pro-CTA → Paywall (3.1.2).
        let bericht = app.descendants(matching: .any)["detail.bericht"].firstMatch
        if !bericht.isHittable { app.swipeUp() }
        XCTAssertTrue(bericht.waitForExistence(timeout: 5), "Prüfbericht-Link fehlt.")
        bericht.tap()

        let proCTA = app.buttons["bericht.pro.cta"]
        XCTAssertTrue(proCTA.waitForExistence(timeout: 5), "Pro-CTA im Bericht fehlt.")
        // In der List kann der CTA unterhalb des Folds liegen — scrollen, bis er
        // wirklich trefferfähig ist (ein einzelner swipeUp reichte in CI nicht immer).
        var scrolls = 0
        while !proCTA.isHittable, scrolls < 4 {
            app.swipeUp()
            scrolls += 1
        }
        XCTAssertTrue(proCTA.isHittable, "Pro-CTA bleibt nach Scrollen unerreichbar.")
        proCTA.tap()
        let restore = app.buttons["Restore"]
        if !restore.waitForExistence(timeout: 5) {
            proCTA.tap() // Nachfass-Tap, falls der erste im Übergang verschluckt wurde
        }
        // Diagnose direkt in die Assert-Message (xcpretty verschluckt print/stdout,
        // druckt aber Failure-Messages vollständig).
        var diag = ""
        if !restore.waitForExistence(timeout: 10) {
            let labels = app.buttons.allElementsBoundByIndex.prefix(30).map(\.label)
            diag = "state=\(app.state.rawValue) ctaValue=\(proCTA.value ?? "?") "
                 + "ctaNochDa=\(proCTA.exists) buttons=\(labels.joined(separator: "|"))"
        }
        XCTAssertTrue(restore.exists,
                      "Paywall erscheint nicht über den Bericht-Pro-CTA. DIAG: \(diag)")
        app.swipeDown(velocity: .fast)

        // 6. Zurück zur Liste → zweite Abrechnung (Free-Limit) → Paywall.
        let backButton = app.navigationBars.buttons.firstMatch
        if backButton.waitForExistence(timeout: 3) { backButton.tap() }   // Bericht → Detail
        let backButton2 = app.navigationBars.buttons.firstMatch
        if backButton2.waitForExistence(timeout: 3) { backButton2.tap() } // Detail → Liste

        let add = app.buttons["pruefen.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5), "Plus-Button fehlt.")
        add.tap()
        XCTAssertTrue(app.buttons["Restore"].waitForExistence(timeout: 10),
                      "Paywall erscheint nicht bei der 2. Abrechnung (Free-Limit).")
        app.swipeDown(velocity: .fast)

        // 7. Übrige Tabs durchklicken: Wissen (Katalog), Fristen (Countdown), Settings.
        let learnTab = app.tabBars.buttons["Learn"]
        XCTAssertTrue(learnTab.waitForExistence(timeout: 5), "Learn-Tab fehlt.")
        learnTab.tap()
        let wissenRow = app.descendants(matching: .any)["wissen.row.grundsteuer"].firstMatch
        XCTAssertTrue(wissenRow.waitForExistence(timeout: 5),
                      "Wissens-Katalog zeigt die Grundsteuer-Zeile nicht.")
        wissenRow.tap()
        let back = app.navigationBars.buttons.firstMatch
        if back.waitForExistence(timeout: 3) { back.tap() }

        let deadlinesTab = app.tabBars.buttons["Deadlines"]
        XCTAssertTrue(deadlinesTab.waitForExistence(timeout: 5), "Deadlines-Tab fehlt.")
        deadlinesTab.tap()
        XCTAssertTrue(app.staticTexts["fristen.countdown"].waitForExistence(timeout: 5),
                      "Fristen-Countdown erscheint nicht für die angelegte Abrechnung.")

        let settingsTab = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 5), "Settings-Tab fehlt.")
        settingsTab.tap()
        XCTAssertTrue(app.buttons["settings.deleteAll"].waitForExistence(timeout: 5),
                      "Einstellungen zeigen den Alle-Daten-loeschen-Punkt nicht.")
    }
}
