import XCTest

/// Erzeugt die Store-Screenshots (EN + DE) mit Demo-Daten.
/// Läuft NUR im `belegtresor-screenshots`-Workflow (-only-testing), nicht in der normalen CI.
final class ScreenshotTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Zwei Sprachen mit je vier Aufnahmen: großzügiges, aber festes Zeitbudget.
        executionTimeAllowance = 600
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
            _ = addUIInterruptionMonitor(withDescription: "Systemdialog \(locale)") { alert in
                for answer in ["Don’t Allow", "Don't Allow", "Nicht erlauben", "Allow", "Erlauben", "OK"]
                where alert.buttons[answer].exists {
                    alert.buttons[answer].tap()
                    return true
                }
                return false
            }
            app.launch()
            dismissSystemBanners()

            // 1. Tresor-Liste mit Demo-Käufen + Ablauf-Badges.
            let firstItem = app.staticTexts
                .containing(NSPredicate(format: "label CONTAINS %@", "iPhone 15"))
                .firstMatch
            XCTAssertTrue(firstItem.waitForExistence(timeout: 15), "Demo-Daten laden nicht (\(locale)).")
            snap(app, "\(locale)_01_vault")

            // 2. Detail (Status-Karte + Frist).
            firstItem.tap()
            sleep(2)
            snap(app, "\(locale)_02_detail")
            let back = app.navigationBars.buttons.firstMatch
            if back.exists { back.tap() }

            // 3. Ablaufend-Tab.
            app.tabBars.buttons.element(boundBy: 1).tap()
            sleep(2)
            snap(app, "\(locale)_03_expiring")

            // 4. Paywall über die gesperrte Kategorie-Statistik (Abo-Review-Screenshot, 2.1(b)).
            // Mehrfach scrollen, bis die gesperrte Statistik sichtbar ist. Ohne
            // Paywall-Screenshot ist die Submission nicht 2.1(b)-konform, daher
            // hartes Assert statt stillem Überspringen.
            let locked = app.buttons["stats.locked"]
            for _ in 0..<5 where !locked.isHittable {
                app.swipeUp()
                sleep(1)
            }
            XCTAssertTrue(locked.waitForExistence(timeout: 5),
                          "Gesperrte Statistik nicht gefunden (\(locale)) — Abo-Review-Screenshot fehlt.")
            locked.tap()
            sleep(2)
            snap(app, "\(locale)_04_paywall")
            app.swipeDown(velocity: .fast)
            sleep(1)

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
