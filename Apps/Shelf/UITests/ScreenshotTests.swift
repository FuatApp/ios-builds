import XCTest

/// Erzeugt die Store-Screenshots (EN + DE) mit Demo-Daten.
/// Läuft NUR im `shelf-screenshots`-Workflow (-only-testing), nicht in der normalen CI.
final class ScreenshotTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Zeitbudget für beide Sprachen (greift mit -test-timeouts-enabled in CI).
        executionTimeAllowance = 600
        // Systemabfragen dürfen keinen Screenshot blockieren.
        _ = addUIInterruptionMonitor(withDescription: "System alert") { alert in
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

            // 1. Bibliothek mit Demo-Büchern.
            let bookRow = app.staticTexts["Project Hail Mary"].firstMatch
            XCTAssertTrue(bookRow.waitForExistence(timeout: 15), "Demo-Bibliothek lädt nicht (\(locale)).")
            snap(app, "\(locale)_01_library")

            // 2. Buch-Detail mit Fortschritt.
            bookRow.tap()
            _ = app.navigationBars.firstMatch.waitForExistence(timeout: 5)
            sleep(1)
            snap(app, "\(locale)_02_detail")
            let back = app.navigationBars.buttons.firstMatch
            if back.exists { back.tap() }

            // 3. Statistik mit Year-in-Books-Karte + Streak (Karte braucht Renderzeit).
            let statsTab = app.tabBars.buttons.element(boundBy: 1)
            statsTab.tap()
            sleep(3)
            snap(app, "\(locale)_03_stats")

            // 4. Paywall über die gesperrte Detail-Statistik (Abo-Review-Screenshot, 2.1(b)).
            let locked = app.buttons["stats.detail.locked"]
            if !locked.isHittable { app.swipeUp() }
            if locked.waitForExistence(timeout: 5) {
                locked.tap()
                sleep(2)
                snap(app, "\(locale)_04_paywall")
                app.swipeDown(velocity: .fast)
                sleep(1)
            }

            app.terminate()
        }
    }

    /// System-Notification-Banner (z.B. "Ready for Apple Intelligence") wegwischen —
    /// sie legen sich sonst über die Store-Screenshots.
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
