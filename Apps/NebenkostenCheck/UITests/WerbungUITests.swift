import XCTest

/// UI-Smoke der Werbung (ab 1.2, Ablauf ab Build 6: Aufklärung + „Weiter“, dann iOS). Unter `-uitest` startet nie ein Werbe-SDK; `-uitestWerbeplatz`
/// zeigt den Platz als Attrappe, `-uitestVollversion` startet wie ein Abonnent (Kauf/Restore).
final class WerbungUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Ein Hänger kostet höchstens dieses Budget (greift mit -test-timeouts-enabled YES).
        executionTimeAllowance = 240
    }

    /// Systemabfragen (Mitteilungen, Tracking) wegklicken, sonst blockieren sie den nächsten Tap.
    /// MainActor-gebunden (Swift 6), deshalb hier statt in setUp.
    @MainActor
    private func systemabfragenAbfangen() {
        addUIInterruptionMonitor(withDescription: "Systemabfragen") { alert in
            for titel in ["Ask App Not to Track", "Don’t Allow", "Don't Allow", "Not Now", "OK",
                          "App bitten, kein Tracking durchzuführen", "Nicht erlauben", "Später", "Ok"] {
                let knopf = alert.buttons[titel]
                if knopf.exists { knopf.tap(); return true }
            }
            return false
        }
    }

    @MainActor
    private func starten(_ zusatz: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest", "-uitestWerbeplatz", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + zusatz
        app.launch()
        return app
    }

    @MainActor
    private func werbeplatz(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["werbung.platz"].firstMatch
    }

    /// Onboarding durchtippen; dabei darf nirgends ein Werbeplatz stehen.
    @MainActor
    private func onboardingAbschliessen(_ app: XCUIApplication) {
        let weiter = app.buttons["onboarding.next"]
        var schritte = 0
        while weiter.waitForExistence(timeout: 3), schritte < 5 {
            XCTAssertFalse(werbeplatz(app).exists, "Werbeplatz im Onboarding.")
            weiter.tap()
            schritte += 1
        }
        let los = app.buttons["onboarding.start"]
        if los.waitForExistence(timeout: 3) {
            XCTAssertFalse(werbeplatz(app).exists, "Werbeplatz im Onboarding.")
            los.tap()
        }
        XCTAssertTrue(app.tabBars.buttons["Check"].waitForExistence(timeout: 10), "Tab-Leiste fehlt nach dem Onboarding.")
    }

    @MainActor
    func testGratisZeigtWerbeplatzAberNichtInPaywall() throws {
        systemabfragenAbfangen()
        let app = starten([])
        onboardingAbschliessen(app)

        // Prüfen-Tab (Nutzerdaten) trägt nie Werbung.
        XCTAssertFalse(werbeplatz(app).exists, "Werbeplatz auf dem Prüfen-Tab.")

        // Wissens-Übersicht: erst die Aufklärung mit genau einem Knopf („Continue“), danach die Banner-Fläche.
        // Keine Wahl in der App: Ein zweiter Knopf (Ja/Nein) würde den iOS-Dialog umgehen (5.1.1(iv)).
        app.tabBars.buttons["Learn"].tap()
        XCTAssertTrue(werbeplatz(app).waitForExistence(timeout: 20), "Gratisversion zeigt keinen Werbeplatz.")
        let weiter = app.buttons["werbung.aufklaerung.weiter"]
        XCTAssertTrue(weiter.waitForExistence(timeout: 5), "Aufklärung mit „Continue“ fehlt am Werbeplatz.")
        XCTAssertEqual(werbeplatz(app).buttons.count, 1, "Am Werbeplatz darf es nur den einen Knopf geben.")
        XCTAssertFalse(app.buttons["werbung.antwort.neutral"].exists, "Alte Ja/Nein-Vorfrage ist noch da.")
        XCTAssertFalse(app.buttons["werbung.antwort.zugeschnitten"].exists, "Alte Ja/Nein-Vorfrage ist noch da.")
        weiter.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Ad area (test)'")).firstMatch.waitForExistence(timeout: 5), "Banner-Fläche erscheint nach „Continue“ nicht.")

        // Detailseite einer Kostenart: kein Banner.
        let zeile = app.descendants(matching: .any)["wissen.row.grundsteuer"].firstMatch
        XCTAssertTrue(zeile.waitForExistence(timeout: 5), "Katalog-Zeile fehlt.")
        zeile.tap()
        XCTAssertTrue(app.navigationBars.buttons.firstMatch.waitForExistence(timeout: 5))
        let weg = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: werbeplatz(app))
        wait(for: [weg], timeout: 5)
        app.navigationBars.buttons.firstMatch.tap()

        // Einstellungen: echter iOS-Stand + Knopf in die iOS-Einstellungen, kein eigener Schalter.
        // Danach Paywall ohne Werbeplatz.
        app.tabBars.buttons["Settings"].tap()
        let freigabe = app.descendants(matching: .any)["werbung.einstellung.freigabe"].firstMatch
        XCTAssertTrue(freigabe.waitForExistence(timeout: 5), "iOS-Stand der Werbe-ID fehlt in den Einstellungen.")
        XCTAssertTrue(app.buttons["werbung.einstellung.ios"].exists, "Knopf in die iOS-Einstellungen fehlt.")
        XCTAssertFalse(app.switches["werbung.einstellung.personalisiert"].exists, "Alter eigener Schalter ist noch da.")
        let pro = app.buttons["Unlock Pro"]
        XCTAssertTrue(pro.waitForExistence(timeout: 5), "Pro-Knopf fehlt.")
        pro.tap()
        XCTAssertTrue(app.buttons["Restore"].waitForExistence(timeout: 10), "Paywall erscheint nicht.")
        XCTAssertFalse(werbeplatz(app).exists, "Werbeplatz in der Paywall.")
        app.swipeDown(velocity: .fast)
    }

    @MainActor
    func testVollversionZeigtKeinenWerbeplatz() throws {
        systemabfragenAbfangen()
        let app = starten(["-uitestVollversion"])
        onboardingAbschliessen(app)

        app.tabBars.buttons["Learn"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["wissen.row.grundsteuer"].firstMatch.waitForExistence(timeout: 5),
                      "Wissens-Katalog lädt nicht.")
        XCTAssertFalse(werbeplatz(app).waitForExistence(timeout: 8), "Vollversion zeigt einen Werbeplatz.")

        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["settings.deleteAll"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["werbung.einstellung.freigabe"].firstMatch.exists,
                       "Vollversion zeigt Werbe-Einstellungen.")
        XCTAssertFalse(app.buttons["werbung.einstellung.ios"].exists, "Vollversion zeigt Werbe-Einstellungen.")
    }
}
