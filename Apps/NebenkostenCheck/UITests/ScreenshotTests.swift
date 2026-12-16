import XCTest

/// Erzeugt die Store-Screenshots (DE + EN) mit Demo-Daten (Muster-Abrechnung 2024,
/// 14 Positionen inkl. Ampel-Treffern). Läuft NUR im Screenshot-Workflow
/// (-only-testing), nicht in der normalen CI. DE zuerst — Deutschland ist der Zielmarkt.
final class ScreenshotTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Zeitbudget je Test (greift mit -test-timeouts-enabled YES): ein Hänger bricht hier ab.
        executionTimeAllowance = 600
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
    func testCaptureStoreScreenshots() throws {
        systemabfragenAbfangen()
        for (locale, language) in [("de-DE", "de"), ("en-US", "en")] {
            let app = XCUIApplication()
            app.launchArguments += [
                "-AppleLanguages", "(\(language))",
                "-AppleLocale", locale.replacingOccurrences(of: "-", with: "_"),
                "-uiScreenshots",
                "-studio.onboarding.completed", "YES",
            ]
            app.launch()
            dismissSystemBanners()

            // 1. Prüfen-Liste mit der Demo-Abrechnung.
            XCTAssertTrue(app.tabBars.buttons.element(boundBy: 0).waitForExistence(timeout: 15),
                          "Tab-Bar erscheint nicht (\(locale)).")
            sleep(2)
            snap(app, "\(locale)_01_pruefen")

            // 2. Abrechnungs-Detail (Positionen).
            let row = app.descendants(matching: .any)["pruefen.row"].firstMatch
            if row.waitForExistence(timeout: 5) {
                row.tap()
                sleep(2)
                snap(app, "\(locale)_02_detail")

                // 3. Prüfbericht: Formal + Ampel + §35a (-uiScreenshots zeigt Pro-Flächen).
                let bericht = app.descendants(matching: .any)["detail.bericht"].firstMatch
                if !bericht.isHittable { app.swipeUp() }
                if bericht.waitForExistence(timeout: 5) {
                    bericht.tap()
                    sleep(2)
                    snap(app, "\(locale)_03_bericht")
                    app.swipeUp()
                    sleep(1)
                    snap(app, "\(locale)_04_bericht_35a")
                    let back = app.navigationBars.buttons.firstMatch
                    if back.exists { back.tap() }
                }
            }

            // 5. Wissen-Katalog.
            app.tabBars.buttons.element(boundBy: 1).tap()
            sleep(2)
            snap(app, "\(locale)_05_wissen")

            // 6. Fristen-Countdown.
            app.tabBars.buttons.element(boundBy: 2).tap()
            sleep(2)
            snap(app, "\(locale)_06_fristen")

            // 7. Paywall (Abo-Review-Screenshot, 2.1(b)): über den Bericht-CTA gibt es
            //    unter -uiScreenshots keinen Gate — stattdessen Settings → Pro freischalten.
            app.tabBars.buttons.element(boundBy: 3).tap()
            let unlock = app.buttons.matching(
                NSPredicate(format: "identifier == 'settings.unlockPro' OR label CONTAINS[c] 'Pro'")
            ).firstMatch
            if unlock.waitForExistence(timeout: 5) {
                unlock.tap()
                sleep(2)
                snap(app, "\(locale)_07_paywall")
                app.swipeDown(velocity: .fast)
                sleep(1)
            }

            app.terminate()
        }
    }

    /// System-Notification-Banner wegwischen — sie legen sich über die Screenshots.
    @MainActor
    private func dismissSystemBanners() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<3 {
            let banner = springboard.otherElements["NotificationShortLookView"].firstMatch
            guard banner.waitForExistence(timeout: 2) else { break }
            banner.swipeUp()
            sleep(1)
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
