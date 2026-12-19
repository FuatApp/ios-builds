import XCTest

/// Werbeplatz (ab 1.2): Gratis zeigt ihn auf den Übersichten, nie über der Paywall;
/// die Vollversion zeigt keinen. Ohne SDK: `-uitestShowcaseMock` stellt den Platz als Attrappe dar.
final class ShowcaseSlotUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Hänger-Schutz: festes Zeitbudget je Test (greift mit -test-timeouts-enabled).
        executionTimeAllowance = 180
    }

    @MainActor
    private func start(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + extra
        // Systemdialoge (Mitteilungen, Tracking, Kamera) würden die UI blockieren: wegtippen.
        _ = addUIInterruptionMonitor(withDescription: "Systemdialog") { alert in
            let answers = ["Ask App Not to Track", "App bitten, nicht zu tracken", "Don’t Allow", "Don't Allow",
                           "Nicht erlauben", "Allow", "Erlauben", "OK", "Not Now", "Später"]
            for answer in answers where alert.buttons[answer].exists {
                alert.buttons[answer].tap()
                return true
            }
            return false
        }
        app.launch()
        finishOnboarding(app)
        return app
    }

    @MainActor
    private func finishOnboarding(_ app: XCUIApplication) {
        let next = app.buttons["onboarding.next"]
        var taps = 0
        while next.waitForExistence(timeout: 3), taps < 5 {
            next.tap()
            taps += 1
        }
        let begin = app.buttons["onboarding.start"]
        if begin.waitForExistence(timeout: 3) { begin.tap() }
        XCTAssertTrue(app.navigationBars["Vault"].waitForExistence(timeout: 10), "Tresor erscheint nicht")
        // Interruption-Monitor bekommt eine Interaktion, falls ein Systemdialog wartet.
        app.navigationBars["Vault"].tap()
    }

    @MainActor
    private func slot(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["showcase.slot"].firstMatch
    }

    @MainActor
    func testFreeTierShowsShowcaseButNeverOverPaywall() throws {
        let app = start([ShowcaseArgs.mock])

        // 1. Tresor-Übersicht: zuerst die Erklärung am Werbeplatz, mit genau einem Knopf.
        XCTAssertTrue(slot(app).waitForExistence(timeout: 10), "Gratis: Werbeplatz fehlt auf der Tresor-Übersicht")
        let next = app.buttons["showcase.intro.continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 5), "Erklärung mit „Weiter“ fehlt")
        // 1.3: Der automatische iOS-Dialog beim Start ist unter Automation abgeschaltet.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertFalse(springboard.alerts.firstMatch.waitForExistence(timeout: 2), "Systemdialog im UI-Test")
        XCTAssertFalse(app.alerts.firstMatch.exists, "Dialog im UI-Test")
        // 5.1.1(iv): keine eigene Ja/Nein-Wahl vor dem iOS-Dialog.
        XCTAssertFalse(app.buttons["showcase.answer.neutral"].exists, "Alte Ja/Nein-Frage ist noch da")
        XCTAssertFalse(app.buttons["showcase.answer.interests"].exists, "Alte Ja/Nein-Frage ist noch da")
        next.tap()
        XCTAssertTrue(app.descendants(matching: .any)["showcase.slot"].firstMatch.waitForExistence(timeout: 5),
                      "Nach „Weiter“ fehlt der Werbeplatz")
        XCTAssertFalse(app.buttons["showcase.intro.continue"].waitForExistence(timeout: 2),
                       "Erklärung bleibt nach „Weiter“ stehen")

        // 2. Ablaufend-Übersicht zeigt den Platz ebenfalls.
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(slot(app).waitForExistence(timeout: 5), "Werbeplatz fehlt auf „Ablaufend“")

        // 3. Einstellungen: echter iOS-Stand statt eigenem Schalter, plus Weg in die iOS-Einstellungen.
        app.tabBars.buttons.element(boundBy: 2).tap()
        let permission = app.descendants(matching: .any)["showcase.settings.permission"].firstMatch
        for _ in 0..<5 where !permission.exists {
            app.swipeUp()
        }
        XCTAssertTrue(permission.waitForExistence(timeout: 5), "Einstellungen zeigen den iOS-Stand nicht")
        XCTAssertTrue(app.descendants(matching: .any)["showcase.settings.system"].firstMatch.exists,
                      "Weg in die iOS-Einstellungen fehlt")
        XCTAssertFalse(app.descendants(matching: .any)["showcase.settings.toggle"].firstMatch.exists,
                       "Eigener Werbe-Schalter ist noch da")

        // 4. Paywall über die gesperrte Statistik: dort darf kein Werbeplatz bedienbar sein.
        app.tabBars.buttons.element(boundBy: 1).tap()
        let locked = app.buttons["stats.locked"]
        for _ in 0..<4 where !(locked.exists && locked.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(locked.waitForExistence(timeout: 5), "Gesperrte Statistik fehlt")
        locked.tap()
        XCTAssertTrue(app.buttons["Restore"].waitForExistence(timeout: 10), "Paywall erscheint nicht")
        let adInPaywall = slot(app)
        XCTAssertFalse(adInPaywall.exists && adInPaywall.isHittable, "Werbeplatz in der Paywall sichtbar")
    }

    @MainActor
    func testProSubscriberSeesNoShowcase() throws {
        let app = start([ShowcaseArgs.mock, ShowcaseArgs.owner])

        XCTAssertFalse(slot(app).waitForExistence(timeout: 4), "Vollversion: Werbeplatz auf der Tresor-Übersicht")
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertFalse(slot(app).waitForExistence(timeout: 3), "Vollversion: Werbeplatz auf „Ablaufend“")
        app.tabBars.buttons.element(boundBy: 2).tap()
        XCTAssertFalse(app.descendants(matching: .any)["showcase.settings.permission"].firstMatch.waitForExistence(timeout: 3),
                       "Vollversion: Werbe-Einstellungen sichtbar")
    }
}

/// Spiegel von `ShowcaseLaunchArgs` in der App (UI-Tests sehen den App-Code nicht).
private enum ShowcaseArgs {
    static let mock = "-uitestShowcaseMock"
    static let owner = "-uitestProOwner"
}
