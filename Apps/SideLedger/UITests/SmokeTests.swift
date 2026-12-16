import XCTest

/// Smoke-Test (§14.2): startet die echte App im Simulator und klickt die Kern-Flows durch.
/// Zweck: Runtime-Crashes (fehlende Umgebung, kaputte Navigation, endloser Spinner)
/// in CI fangen — es gibt keinen menschlichen Tester.
/// Anker: navigationBars/Tab-Buttons + Accessibility-IDs, KEINE LabeledContent-Text-Matches.
final class SmokeTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Zeitbudget je Test: ein Hänger bricht nach 4 Minuten ab statt den CI-Lauf zu blockieren.
        executionTimeAllowance = 240
    }

    /// Startet die App im Testmodus (`-uitest`: nie Werbe-SDK, kein Review-Prompt) mit fester Sprache.
    @MainActor
    private func launchApp(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + extra
        // Systemabfragen (Tracking, Fotos, Mitteilungen) würden die UI blockieren: immer ablehnen.
        _ = addUIInterruptionMonitor(withDescription: "SideLedger system alert") { alert in
            let labels = ["Ask App Not to Track", "App bitten, nicht zu tracken", "Don’t Allow", "Don't Allow",
                          "Nicht erlauben", "Not Now", "Später", "OK"]
            for label in labels where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
        app.launch()
        return app
    }

    @MainActor
    private func anyElement(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor
    func testOnboardingAddIncomeAndPaywall() throws {
        let app = launchApp()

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

        // 2. Haupttab ist erreichbar (Tab-Button + Nav-Bar als robuste Anker).
        XCTAssertTrue(app.tabBars.buttons["Income"].waitForExistence(timeout: 10),
                      "Einnahmen-Tab erscheint nicht — App hängt nach dem Onboarding.")
        XCTAssertTrue(app.navigationBars["Income"].waitForExistence(timeout: 10),
                      "Einnahmen-Screen rendert nicht (Nav-Bar fehlt).")

        // 3. Einnahme anlegen: Empty-State-CTA (frischer Simulator) oder Toolbar-Plus.
        let emptyCTA = app.buttons["income.empty.cta"]
        if emptyCTA.waitForExistence(timeout: 3) {
            emptyCTA.tap()
        } else {
            XCTAssertTrue(app.buttons["income.add"].waitForExistence(timeout: 5),
                          "Weder Empty-State-Button noch Plus-Button gefunden.")
            app.buttons["income.add"].tap()
        }

        let amount = app.textFields["quickadd.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5), "Betragsfeld fehlt im QuickAddSheet.")
        amount.tap()
        amount.typeText("1234.56")

        let save = app.buttons["quickadd.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 3), "Sichern-Button fehlt.")
        save.tap()

        // Zelle mit dem Betrag existiert (CONTAINS statt exaktem Währungsformat —
        // das Währungssymbol hängt an der Simulator-Region).
        let amountText = app.staticTexts
            .containing(NSPredicate(format: "label CONTAINS %@", "1,234.56"))
            .firstMatch
        XCTAssertTrue(amountText.waitForExistence(timeout: 5),
                      "Gespeicherte Einnahme erscheint nicht in der Liste.")

        // 4. Rücklage-Tab rendert die Kernzahl.
        app.tabBars.buttons["Set-Aside"].tap()
        XCTAssertTrue(app.staticTexts["Set aside"].firstMatch.waitForExistence(timeout: 10),
                      "Dashboard rendert nicht (Set-aside-Zahl fehlt).")

        // 5. Jahres-Zeitraum als Free-Nutzer → Paywall mit Restore-Button (3.1.2).
        let yearSegment = app.buttons["Year"].firstMatch
        XCTAssertTrue(yearSegment.waitForExistence(timeout: 5), "Zeitraum-Segment Jahr fehlt.")
        yearSegment.tap()
        XCTAssertTrue(app.buttons["Restore"].waitForExistence(timeout: 10),
                      "Paywall erscheint nicht oder Restore-Button fehlt (3.1.2).")

        // Paywall wieder schließen (best effort — der Test-Kern ist oben abgesichert).
        let close = app.buttons["Close"].firstMatch
        if close.waitForExistence(timeout: 2) {
            close.tap()
        }
    }

    /// Gratisversion: Werbeplatz (Hinweis mit einem Knopf, dann Banner) in den Einstellungen – aber nie
    /// in der Paywall. `-adStub` zeigt eine Attrappe; in Tests startet nie ein Werbe-SDK und iOS fragt nie.
    @MainActor
    func testFreeVersionShowsAdSlotButPaywallStaysClean() throws {
        let app = launchApp(["-adStub", "-studio.onboarding.completed", "YES"])

        let settingsTab = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 15), "Tab-Leiste fehlt")
        settingsTab.tap()

        // 5.1.1(iv): nur ein Hinweis mit „Weiter“, keine eigene Wahl vor dem iOS-Dialog.
        let next = app.buttons["ledger.ad.primer.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 10), "Hinweis mit „Weiter“ fehlt in der Gratisversion")
        XCTAssertFalse(app.buttons["ledger.ad.answer.generic"].exists, "Alte Ja/Nein-Wahl ist noch da")
        XCTAssertFalse(app.buttons["ledger.ad.answer.personalized"].exists, "Alte Ja/Nein-Wahl ist noch da")
        next.tap()
        XCTAssertTrue(anyElement(app, "ledger.ad.banner").waitForExistence(timeout: 5),
                      "Werbeplatz fehlt nach „Weiter“")
        XCTAssertFalse(app.buttons["ledger.ad.primer.next"].waitForExistence(timeout: 2),
                       "Hinweis bleibt nach „Weiter“ stehen")

        // Einstellungen: echter iOS-Stand statt eigenem Schalter, plus Weg in die iOS-Einstellungen.
        XCTAssertTrue(anyElement(app, "ledger.ad.adid").waitForExistence(timeout: 5),
                      "iOS-Stand der Werbe-ID fehlt in den Einstellungen")
        XCTAssertTrue(anyElement(app, "ledger.ad.openTracking").exists, "Weg in die iOS-Einstellungen fehlt")
        XCTAssertFalse(anyElement(app, "ledger.ad.setting.personalized").exists, "Eigener Werbe-Schalter ist noch da")

        let unlock = app.buttons["Unlock Pro"].firstMatch
        XCTAssertTrue(unlock.waitForExistence(timeout: 5), "Pro-freischalten-Zeile fehlt")
        unlock.tap()
        XCTAssertTrue(app.buttons["paywall.close"].waitForExistence(timeout: 10), "Paywall öffnet nicht")
        // Die Paywall ist ein Sheet: Ein Banner darf weder darin stehen noch sichtbar durchscheinen.
        let banner = anyElement(app, "ledger.ad.banner")
        XCTAssertFalse(banner.exists && banner.isHittable, "Werbung in der Paywall")
        XCTAssertFalse(app.buttons["ledger.ad.primer.next"].exists, "Werbehinweis in der Paywall")
        app.buttons["paywall.close"].tap()
    }

    /// Vollversion (wie nach Kauf oder Wiederherstellen): weder Hinweis noch Banner noch Werbe-Einstellungen.
    @MainActor
    func testFullVersionHasNoAdSlot() throws {
        let app = launchApp(["-adStub", "-adOwner", "-studio.onboarding.completed", "YES"])

        let settingsTab = app.tabBars.buttons["Settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 15), "Tab-Leiste fehlt")
        settingsTab.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["ledger.ad.primer.next"].waitForExistence(timeout: 3),
                       "Werbehinweis trotz Vollversion")
        XCTAssertFalse(anyElement(app, "ledger.ad.banner").exists, "Werbeplatz trotz Vollversion")
        XCTAssertFalse(anyElement(app, "ledger.ad.adid").exists,
                       "Werbe-Einstellungen trotz Vollversion")

        app.tabBars.buttons["Income"].tap()
        XCTAssertTrue(app.navigationBars["Income"].waitForExistence(timeout: 10))
        XCTAssertFalse(anyElement(app, "ledger.ad.banner").exists, "Werbeplatz in der Liste trotz Vollversion")
    }
}
