import XCTest

/// Erzeugt die Store-Screenshots (EN + DE) mit Demo-Daten.
/// Läuft NUR im `sideledger-screenshots`-Workflow (-only-testing), nicht in der normalen CI.
final class ScreenshotTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Zeitbudget: zwei Sprachen mit je vier Bildern, Hänger brechen nach 10 Minuten ab.
        executionTimeAllowance = 600
        // Systemabfragen dürfen keinen Screenshot blockieren (unter -uiScreenshots läuft ohnehin keine Werbung).
        _ = addUIInterruptionMonitor(withDescription: "SideLedger system alert") { alert in
            for label in ["Don’t Allow", "Don't Allow", "Nicht erlauben", "Not Now", "Später", "OK"]
            where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
    }

    @MainActor
    func testCaptureStoreScreenshots() throws {
        for (locale, language) in [("en-US", "en"), ("de-DE", "de")] {
            let app = XCUIApplication()
            app.launchArguments += [
                "-AppleLanguages", "(\(language))",
                "-AppleLocale", locale.replacingOccurrences(of: "-", with: "_"),
                "-uiScreenshots",
                "-studio.onboarding.completed", "YES",
            ]
            app.launch()
            dismissSystemBanners()

            // 1. Einnahmen-Liste mit Demo-Daten (Zeile = "Kunde · Datum" → CONTAINS).
            let firstEntry = app.staticTexts
                .containing(NSPredicate(format: "label CONTAINS %@", "Studio Nordlicht"))
                .firstMatch
            XCTAssertTrue(firstEntry.waitForExistence(timeout: 15), "Demo-Einnahmen laden nicht (\(locale)).")
            snap(app, "\(locale)_02_income")

            // 2. Rücklage-Dashboard (Ring + Kernzahlen) — Haupt-Screenshot.
            app.tabBars.buttons.element(boundBy: 1).tap()
            sleep(2)
            snap(app, "\(locale)_01_dashboard")

            // 3. Paywall über die gesperrte Jahres-Projektion (Abo-Review-Screenshot, 2.1(b)).
            // Direkt nach dem Dashboard-Snap — wir sind schon auf Tab 1 und es ist kein
            // Sheet offen (das Quick-Add-Sheet plus Tastatur hat vorher den Tab-Wechsel
            // geschluckt: hit point {-1,-1}). Ohne Paywall-Screenshot ist die Submission
            // nicht 2.1(b)-konform, daher hartes Assert statt stillem Überspringen.
            let unlock = app.buttons["reserve.projection.unlock"]
            for _ in 0..<5 where !unlock.isHittable {
                app.swipeUp()
                sleep(1)
            }
            XCTAssertTrue(unlock.waitForExistence(timeout: 5),
                          "Paywall-Unlock-Button nicht gefunden (\(locale)) — Abo-Review-Screenshot fehlt.")
            unlock.tap()
            sleep(2)
            snap(app, "\(locale)_04_paywall")
            let close = app.buttons["paywall.close"].firstMatch
            if close.waitForExistence(timeout: 5) { close.tap() } else { app.swipeDown(velocity: .fast) }
            sleep(1)

            // 4. Quick-Add-Sheet („Einnahme in Sekunden") — als letzter Schritt, weil das
            // Sheet mit offener Tastatur nicht zuverlässig zu schließen ist.
            app.tabBars.buttons.element(boundBy: 0).tap()
            let add = app.buttons["income.add"].firstMatch
            if add.waitForExistence(timeout: 5) {
                add.tap()
                let amount = app.textFields["quickadd.amount"].firstMatch
                if amount.waitForExistence(timeout: 5) {
                    amount.tap()
                    amount.typeText("1250")
                    sleep(1)
                    snap(app, "\(locale)_03_quickadd")
                }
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
