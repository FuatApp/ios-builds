import XCTest

/// Smoke-Tests: startet die echte App im Simulator (Demo-Daten, nicht Pro) und öffnet jeden
/// Screen. Niemand testet manuell; das hier muss Abstürze und tote Navigation finden.
final class SmokeTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = launchApp(arguments: ["-uitest"])
        waitForDashboard(app)
        return app
    }

    @MainActor
    func testDashboardAppears() throws {
        let app = launch()
        XCTAssertTrue(element(app, "dashboard.tripToggle").waitForExistence(timeout: 10))
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor
    func testEveryScreenOpensAndReturns() throws {
        let app = launch()
        for screen in Screen.allCases {
            open(screen, in: app)
            backToDashboard(app)
        }
    }

    /// Die Signatur steht als Erstes auf dem Dashboard und sagt, dass sie eine Vorschau ist.
    @MainActor
    func testCockpitIsFirstAndLabelledPreview() throws {
        let app = launch()
        XCTAssertTrue(element(app, "cockpit").waitForExistence(timeout: 10), "Cockpit fehlt")
        XCTAssertTrue(element(app, "cockpit.label").exists, "Vorschau-Hinweis fehlt")
        XCTAssertLessThan(element(app, "cockpit").frame.minY, element(app, "nav.setup").frame.minY,
                          "Cockpit muss vor der Navigation stehen")
    }

    /// Gratis: Pro-Zifferblatt lässt sich ansehen, die Leiste führt zur Paywall, freie Wahl braucht sie nicht.
    @MainActor
    func testStudioShowsProFaceAsPreviewAndGatesIt() throws {
        let app = launch()
        open(.studio, in: app)
        let unlock = element(app, "studio.unlock")
        XCTAssertFalse(unlock.exists, "Standard-Entwurf darf keine Pro-Leiste zeigen")

        let nixie = element(app, "studio.face.nixie")
        XCTAssertTrue(nixie.waitForExistence(timeout: 10), "Zifferblatt fehlt")
        nixie.tap()
        XCTAssertTrue(unlock.waitForExistence(timeout: 5), "Pro-Zifferblatt ohne Hinweis auf Pro")
        XCTAssertTrue(element(app, "studio.preview").exists, "Vorschau fehlt")

        unlock.tap()
        XCTAssertTrue(element(app, "screen.paywall").waitForExistence(timeout: 15), "Paywall öffnet nicht")
        element(app, "paywall.close").tap()

        let mono = element(app, "studio.face.mono")
        XCTAssertTrue(mono.waitForExistence(timeout: 10))
        mono.tap()
        XCTAssertFalse(unlock.waitForExistence(timeout: 2), "Gratis-Zifferblatt zeigt weiter die Pro-Leiste")
    }

    @MainActor
    func testTripsScreenShowsChart() throws {
        let app = launch()
        open(.trips, in: app)
        XCTAssertTrue(element(app, "trips.chart").waitForExistence(timeout: 15), "Wochen-Diagramm fehlt")
    }

    @MainActor
    func testSetupWalkthroughReachesDone() throws {
        let app = launch()
        open(.setup, in: app)
        let next = element(app, "setup.next")
        let done = element(app, "setup.done")
        var taps = 0
        while !done.exists && taps < 12 {
            XCTAssertTrue(next.waitForExistence(timeout: 10), "setup.next fehlt nach \(taps) Schritten")
            next.tap()
            taps += 1
            _ = done.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(done.waitForExistence(timeout: 10), "Einrichtung erreicht nie setup.done")
        done.tap()
        waitForDashboard(app)
    }

    @MainActor
    func testPaywallOpensAndCloses() throws {
        let app = launch()
        let pro = element(app, "nav.pro")
        XCTAssertTrue(pro.waitForExistence(timeout: 15), "nav.pro fehlt (Demo ist nicht Pro)")
        pro.tap()
        XCTAssertTrue(element(app, "screen.paywall").waitForExistence(timeout: 15), "Paywall öffnet nicht")
        assertPaywallCompliant(app)
        // Plan wechseln: Lifetime auswählbar, Bedingungen bleiben sichtbar.
        let lifetime = element(app, "paywall.plan.lifetime")
        lifetime.tap()
        XCTAssertTrue(element(app, "paywall.termsLine").waitForExistence(timeout: 5))
        let close = element(app, "paywall.close")
        XCTAssertTrue(close.exists, "Schließen fehlt")
        close.tap()
        waitForDashboard(app)
        XCTAssertFalse(element(app, "screen.paywall").waitForExistence(timeout: 2), "Paywall bleibt offen")
    }

    /// Guideline 3.1.2: Pläne, Preis/Laufzeit/Verlängerung, Kaufknopf, Wiederherstellen, EULA,
    /// Datenschutz — alles ohne Scrollen anfassbar; „Werbefrei" steht in der Nutzenliste.
    @MainActor
    private func assertPaywallCompliant(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let buy = element(app, "paywall.buy")
        XCTAssertTrue(buy.waitForExistence(timeout: 10), "Kaufen-Knopf fehlt", file: file, line: line)
        for id in ["paywall.plan.yearly", "paywall.plan.monthly", "paywall.plan.lifetime",
                   "paywall.termsLine", "paywall.restore", "paywall.eula", "paywall.privacy"] {
            let e = element(app, id)
            XCTAssertTrue(e.waitForExistence(timeout: 5), "\(id) fehlt", file: file, line: line)
            XCTAssertTrue(e.isHittable, "\(id) nicht ohne Scrollen sichtbar", file: file, line: line)
        }
        XCTAssertTrue(buy.isHittable, "Kaufen-Knopf nicht ohne Scrollen sichtbar", file: file, line: line)
        XCTAssertTrue(buy.isEnabled, "Kaufen-Knopf gesperrt trotz geladener Preise", file: file, line: line)
        XCTAssertTrue(element(app, "paywall.benefit.adfree").exists, "„Werbefrei“ fehlt", file: file, line: line)
        XCTAssertTrue(element(app, "paywall.plan.yearly").isSelected, "Jahr ist nicht vorgewählt", file: file, line: line)
    }

    @MainActor
    func testPaywallFitsAtLargerTextSize() throws {
        // ≈ 1,3× Schrift (xxxLarge). Auf dem iPhone-SE-Simulator ist das der Ernstfall.
        let app = launchApp(arguments: ["-uitest", "-UIPreferredContentSizeCategoryName",
                                        "UICTContentSizeCategoryXXXL"])
        waitForDashboard(app)
        let pro = element(app, "nav.pro")
        XCTAssertTrue(pro.waitForExistence(timeout: 15))
        pro.tap()
        XCTAssertTrue(element(app, "screen.paywall").waitForExistence(timeout: 15))
        assertPaywallCompliant(app)
    }

    @MainActor
    func testPaywallLoadFailureOffersReloadAndNeverUnlocks() throws {
        let app = launchApp(arguments: ["-uitest", "-uitestStoreFail"])
        waitForDashboard(app)
        element(app, "nav.pro").tap()
        XCTAssertTrue(element(app, "screen.paywall").waitForExistence(timeout: 15))
        let reload = element(app, "paywall.reload")
        XCTAssertTrue(reload.waitForExistence(timeout: 10), "„Neu laden“ fehlt")
        let buy = element(app, "paywall.buy")
        XCTAssertTrue(buy.exists)
        XCTAssertFalse(buy.isEnabled, "Kaufen ohne geladenes Produkt möglich")
        reload.tap()
        XCTAssertTrue(reload.waitForExistence(timeout: 10))
        XCTAssertFalse(buy.isEnabled)
        XCTAssertTrue(element(app, "paywall.restore").exists)
    }

    @MainActor
    func testPaywallAppearsOnceAfterFirstParking() throws {
        let app = launchApp(arguments: ["-uitest", "-uitestAutoPaywall"])
        waitForDashboard(app)
        open(.parking, in: app)
        let save = element(app, "parking.save")
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        save.tap()
        XCTAssertTrue(element(app, "screen.paywall").waitForExistence(timeout: 10),
                      "Paywall erscheint nach dem ersten Parkplatz nicht von selbst")
        element(app, "paywall.close").tap()
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        save.tap()
        XCTAssertFalse(element(app, "screen.paywall").waitForExistence(timeout: 4),
                       "Paywall kommt ein zweites Mal von selbst")
    }

    /// Diagnose-Tafel, gezielte Hilfe, Selbsttest: das Kernversprechen gegen „erscheint nicht im Auto".
    @MainActor
    func testSetupDoctorShowsStateHelpAndTest() throws {
        let app = launch()
        open(.setup, in: app)
        let carRow = element(app, "setup.check.car")
        XCTAssertTrue(carRow.waitForExistence(timeout: 10), "„Sichtbar im Auto“ fehlt auf der Tafel")
        carRow.tap()
        XCTAssertTrue(element(app, "setup.fix").waitForExistence(timeout: 5), "Hilfe für Widgets fehlt")
        element(app, "setup.next").tap()
        let test = element(app, "setup.test.start")
        XCTAssertTrue(test.waitForExistence(timeout: 5), "Selbsttest fehlt")
        test.tap()
        XCTAssertTrue(element(app, "setup.test.result").waitForExistence(timeout: 10), "Testergebnis fehlt")
    }

    @MainActor
    func testParkingReminderRemoveAndSet() throws {
        let app = launch()
        open(.parking, in: app)
        app.swipeUp()
        let remove = element(app, "parking.reminder.remove")
        XCTAssertTrue(remove.waitForExistence(timeout: 10), "Demo-Erinnerung fehlt")
        remove.tap()
        // Parkuhr: Standardende eine Stunde ab jetzt, unabhängig von der Uhrzeit des CI-Laufs.
        let meter = app.buttons["Meter"]
        XCTAssertTrue(meter.waitForExistence(timeout: 5), "Auswahl Parkuhr fehlt")
        meter.tap()
        let set = element(app, "parking.reminder.set")
        XCTAssertTrue(set.waitForExistence(timeout: 5))
        XCTAssertTrue(set.isEnabled, "Erinnerung lässt sich nicht setzen")
        set.tap()
        XCTAssertTrue(element(app, "parking.reminder.active").waitForExistence(timeout: 5), "Countdown fehlt")
    }

    @MainActor
    func testOwnSoundsAreProOnlyInFreeVersion() throws {
        let app = launch()
        open(.settings, in: app)
        let entry = element(app, "settings.sounds")
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "Einstieg Töne fehlt")
        entry.tap()
        XCTAssertTrue(element(app, "screen.sounds").waitForExistence(timeout: 10), "Töne öffnen nicht")
        XCTAssertTrue(element(app, "sounds.import.pro").waitForExistence(timeout: 5), "Pro-Hinweis fehlt")
        XCTAssertFalse(element(app, "sounds.import").exists, "Import ohne Pro möglich")
    }

    @MainActor
    func testTripToggleTwiceKeepsAppAlive() throws {
        let app = launch()
        let toggle = element(app, "dashboard.tripToggle")
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        toggle.tap()   // Fahrt beginnt
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.tap()   // Fahrt endet
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(element(app, "screen.dashboard").exists)
    }

    /// 1.1: Unter Automation erscheinen weder der iOS-Tracking-Dialog noch die eigene Werbe-Abfrage
    /// noch die Bewertungsbitte, auch nicht nach dem Erfolgsmoment (Widget gestaltet, zurück).
    @MainActor
    func testNoTrackingConsentOrRatingPromptInAutomation() throws {
        let app = launch()
        open(.studio, in: app)
        let mono = element(app, "studio.face.mono")
        XCTAssertTrue(mono.waitForExistence(timeout: 10))
        mono.tap()
        backToDashboard(app)
        // Länger als Tracking-Pause (0,7 s) und Bewertungs-Pause (1 s) zusammen.
        Thread.sleep(forTimeInterval: 3)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertEqual(springboard.alerts.count, 0, "Systemdialog unter Automation")
        XCTAssertEqual(app.alerts.count, 0, "Dialog in der App unter Automation")
        XCTAssertFalse(element(app, "ads.consent").exists, "Werbe-Abfrage unter Automation")
        XCTAssertTrue(element(app, "nav.setup").isHittable, "Dashboard verdeckt")
    }
}
