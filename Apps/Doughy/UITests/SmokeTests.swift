import XCTest

/// Smoke-Test: startet die echte App im Simulator und klickt die Kern-Flows durch.
/// Zweck: Runtime-Crashes (fehlende Umgebung, kaputte Navigation, endloser Spinner)
/// in CI fangen — es gibt keinen menschlichen Tester.
/// Deterministisch; nur stabile Accessibility-IDs.
final class SmokeTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Festes Zeitbudget je Test (greift mit -test-timeouts-enabled): ein Hänger kostet
        // höchstens diese Zeit, die übrigen Tests laufen weiter.
        executionTimeAllowance = 240
    }

    /// Startet die App im UI-Test-Modus und tippt das Onboarding durch.
    /// -uitest ⇒ in-memory Store + Onboarding zurückgesetzt + kein Permission-Dialog.
    /// Feste Sprache, damit die Tab-Label-Queries deterministisch sind.
    @MainActor
    private func launchPastOnboarding(_ extra: [String] = []) -> XCUIApplication {
        // Systemabfragen (Mitteilungen, Tracking, Kamera …) dürfen keinen Test blockieren.
        _ = addUIInterruptionMonitor(withDescription: "iOS-Abfrage") { alert in
            for label in ["Ask App Not to Track", "App bitten, nicht zu tracken", "Don’t Allow",
                          "Don't Allow", "Nicht erlauben", "Allow", "Erlauben", "OK"] {
                let button = alert.buttons[label]
                if button.exists {
                    button.tap()
                    return true
                }
            }
            return false
        }
        let app = XCUIApplication()
        app.launchArguments += ["-uitest", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + extra
        app.launch()

        // Onboarding durchtippen (stabile Accessibility-IDs aus StudioKit).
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
        return app
    }

    @MainActor
    private func node(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor
    func testOnboardingStarterFeedBakeAndPaywall() throws {
        // 1. Start + Onboarding.
        let app = launchPastOnboarding()

        // 2. Haupttab „Starter" ist erreichbar; Empty-State lädt.
        XCTAssertTrue(app.tabBars.buttons["Starter"].waitForExistence(timeout: 10),
                      "Starter-Tab erscheint nicht — App hängt nach dem Onboarding.")
        let emptyCTA = app.buttons["starter.empty.cta"]
        XCTAssertTrue(emptyCTA.waitForExistence(timeout: 5),
                      "Empty-State-Button (starter.empty.cta) fehlt.")
        emptyCTA.tap()

        // 3. Starter „Herbert" anlegen.
        let nameField = app.textFields["starter.form.name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5), "Namensfeld fehlt.")
        nameField.tap()
        nameField.typeText("Herbert")
        XCTAssertTrue((nameField.value as? String)?.contains("Herbert") == true,
                      "Namensfeld nimmt keinen Text an.")
        let saveStarter = app.buttons["starter.form.save"]
        XCTAssertTrue(saveStarter.waitForExistence(timeout: 3), "Sichern-Button fehlt.")
        XCTAssertTrue(saveStarter.isEnabled, "Sichern bleibt trotz Name deaktiviert.")
        saveStarter.tap()

        // 4. Home zeigt den Charakter: Füttern-Button + Countdown sichtbar.
        let feedButton = app.buttons["starter.feed.button"]
        XCTAssertTrue(feedButton.waitForExistence(timeout: 10),
                      "Füttern-Button erscheint nicht — Home rendert nicht.")
        XCTAssertTrue(app.staticTexts["starter.countdown"].waitForExistence(timeout: 5),
                      "Countdown (starter.countdown) fehlt.")

        // 5. Füttern: Sheet öffnen → sichern → Historie-Eintrag entsteht.
        feedButton.tap()
        let saveFeed = app.buttons["feed.form.save"]
        XCTAssertTrue(saveFeed.waitForExistence(timeout: 5),
                      "Fütterungs-Sheet öffnet nicht (feed.form.save fehlt).")
        saveFeed.tap()
        XCTAssertTrue(feedButton.waitForExistence(timeout: 5),
                      "Home kehrt nach dem Füttern nicht zurück.")

        // 6. Backen-Tab: erstes Brot anlegen.
        app.tabBars.buttons["Bakes"].tap()
        let bakeCTA = app.buttons["bake.empty.cta"]
        if bakeCTA.waitForExistence(timeout: 5) {
            bakeCTA.tap()
        } else {
            XCTAssertTrue(app.buttons["bake.list.add"].waitForExistence(timeout: 5),
                          "Weder Empty-State-Button noch Plus-Button gefunden.")
            app.buttons["bake.list.add"].tap()
        }
        let titleField = app.textFields["bake.form.titleField"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5), "Brot-Titelfeld fehlt.")
        titleField.tap()
        titleField.typeText("Country Loaf")
        let saveBake = app.buttons["bake.form.save"]
        XCTAssertTrue(saveBake.waitForExistence(timeout: 3), "Brot-Sichern-Button fehlt.")
        // Enable-Zustand kann einen UI-Tick nach der Eingabe kommen — kurz pollen.
        var saveEnabled = saveBake.isEnabled
        for _ in 0..<5 where !saveEnabled {
            sleep(1)
            saveEnabled = saveBake.isEnabled
        }
        XCTAssertTrue(saveEnabled, "Brot-Sichern bleibt trotz Titel deaktiviert.")
        saveBake.tap()
        XCTAssertTrue(app.descendants(matching: .any)["bake.row"].firstMatch
                        .waitForExistence(timeout: 10),
                      "Gespeichertes Brot erscheint nicht in der Galerie.")

        // 7. Zweiter Starter als Free → Paywall mit Restore-Button (3.1.2).
        app.tabBars.buttons["Starter"].tap()
        let addStarter = app.buttons["starter.home.add"]
        XCTAssertTrue(addStarter.waitForExistence(timeout: 5),
                      "Plus-Button (starter.home.add) fehlt.")
        addStarter.tap()
        XCTAssertTrue(app.buttons["Restore"].waitForExistence(timeout: 10),
                      "Paywall erscheint nicht oder Restore-Button fehlt (3.1.2).")

        // Paywall wieder schließen (best effort — der Test-Kern ist oben abgesichert).
        app.swipeDown()
    }

    /// Gratisversion: Werbestreifen im Backjournal und im Rechner. Ab 1.2 ohne eigene Vorfrage am
    /// Streifen (der iOS-Tracking-Dialog kommt in der echten App direkt nach dem Onboarding, unter
    /// `-uitest` nie). `-uitestCrumbSlot` zeigt den Platz ohne SDK (in Tests ist LevelPlay nicht gelinkt).
    /// In der Paywall darf kein Banner stehen.
    @MainActor
    func testFreeVersionShowsCrumbStripButNotInPaywall() throws {
        let app = launchPastOnboarding(["-uitestCrumbSlot"])

        XCTAssertTrue(app.tabBars.buttons["Bakes"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Bakes"].tap()
        XCTAssertTrue(node(app, "crumb.banner").waitForExistence(timeout: 10),
                      "Werbeplatz fehlt im Backjournal (Gratis)")
        XCTAssertFalse(app.buttons["crumb.answer.personal"].exists, "Alte Vorfrage steht noch am Streifen")
        XCTAssertFalse(app.buttons["crumb.answer.neutral"].exists, "Alte Vorfrage steht noch am Streifen")

        app.tabBars.buttons["Calculator"].tap()
        XCTAssertTrue(node(app, "crumb.banner").waitForExistence(timeout: 10), "Werbeplatz fehlt im Rechner")

        // Pro-Preset → Paywall. Dort: kein Werbeplatz, keine Werbe-Frage.
        let preset = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'calc.preset.'")).firstMatch
        XCTAssertTrue(preset.waitForExistence(timeout: 5), "Kein Rechner-Preset gefunden")
        preset.tap()
        XCTAssertTrue(app.buttons["Restore"].waitForExistence(timeout: 10), "Paywall erscheint nicht")
        XCTAssertFalse(node(app, "crumb.banner").exists, "Werbeplatz in der Paywall")
        app.swipeDown()
    }

    /// Vollversion (wie nach Kauf oder Wiederherstellen): kein Werbeplatz, kein Werbe-Abschnitt.
    @MainActor
    func testFullVersionShowsNoCrumbStrip() throws {
        let app = launchPastOnboarding(["-uitestCrumbSlot", "-uitestFullVersion"])

        XCTAssertTrue(app.tabBars.buttons["Bakes"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Bakes"].tap()
        XCTAssertTrue(app.buttons["bake.empty.cta"].waitForExistence(timeout: 10))
        XCTAssertFalse(node(app, "crumb.banner").waitForExistence(timeout: 3), "Werbeplatz trotz Vollversion")

        app.tabBars.buttons["Calculator"].tap()
        XCTAssertTrue(app.buttons["calc.saveAsBake"].waitForExistence(timeout: 10))
        XCTAssertFalse(node(app, "crumb.banner").exists)

        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.switches["settings.reminders.toggle"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.switches["settings.crumb.personal"].exists, "Werbe-Einstellung trotz Vollversion")
    }
}
