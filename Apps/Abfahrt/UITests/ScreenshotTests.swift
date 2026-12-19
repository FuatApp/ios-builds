import XCTest

/// Erzeugt die Store-Screenshots (EN + DE). Reiche Demo mit fester Uhr 9:41 (`-uiScreenshots`, Pro);
/// die Paywall kommt aus einem zweiten Start OHNE Pro (`-uiScreenshotsFree`), sonst zeigt sie keine
/// Preise. Die brauchen IAP-Review und Store.
/// Läuft NUR im `abfahrt-screenshots`-Workflow; `abfahrt-ci` überspringt diese Klasse.
final class ScreenshotTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Wartet, bis eine der IDs erscheint.
    @MainActor
    private func waitForAny(_ app: XCUIApplication, _ ids: [String], timeout: TimeInterval = 15) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if ids.contains(where: { element(app, $0).exists }) { return true }
            _ = element(app, ids[0]).waitForExistence(timeout: 1)
        }
        return false
    }

    @MainActor
    func testCaptureStoreScreenshots() throws {
        let languages: [(prefix: String, language: String, locale: String)] = [
            ("en", "en", "en_US"),
            ("de", "de", "de_DE"),
        ]
        for lang in languages {
            captureProScreens(prefix: lang.prefix, language: lang.language, locale: lang.locale)
            capturePaywall(prefix: lang.prefix, language: lang.language, locale: lang.locale)
        }
    }

    @MainActor
    private func captureProScreens(prefix: String, language: String, locale: String) {
        let app = launchApp(arguments: ["-uiScreenshots"], language: language, locale: locale)
        waitForDashboard(app)
        // Dashboard braucht einen Moment, bis Uhr/Wetter/Parkplatz gezeichnet sind.
        XCTAssertTrue(element(app, "dashboard.tripToggle").waitForExistence(timeout: 10))
        snap(app, "\(prefix)_01_dashboard")

        XCTAssertTrue(waitForAny(app, ["cockpit.preview", "cockpit"]), "Cockpit fehlt (\(prefix))")
        snap(app, "\(prefix)_08_cockpit")

        let studio = element(app, "nav.studio")
        XCTAssertTrue(studio.waitForExistence(timeout: 10), "nav.studio fehlt (\(prefix))")
        studio.tap()
        XCTAssertTrue(waitForAny(app, ["studio.root", "screen.studio"]), "Studio öffnet nicht (\(prefix))")
        snap(app, "\(prefix)_09_studio")
        backToDashboard(app)

        open(.widgets, in: app)
        snap(app, "\(prefix)_02_widgets")
        backToDashboard(app)

        open(.trips, in: app)
        XCTAssertTrue(element(app, "trips.chart").waitForExistence(timeout: 15), "Diagramm fehlt (\(prefix))")
        snap(app, "\(prefix)_03_trips")
        backToDashboard(app)

        open(.parking, in: app)
        snap(app, "\(prefix)_04_parking")
        backToDashboard(app)

        open(.setup, in: app)
        XCTAssertTrue(element(app, "setup.check.widget").waitForExistence(timeout: 10), "Diagnose fehlt (\(prefix))")
        snap(app, "\(prefix)_05_setup")
        backToDashboard(app)

        open(.settings, in: app)
        snap(app, "\(prefix)_06_settings")
        backToDashboard(app)
        app.terminate()
    }

    @MainActor
    private func capturePaywall(prefix: String, language: String, locale: String) {
        let app = launchApp(arguments: ["-uiScreenshots", "-uiScreenshotsFree"], language: language, locale: locale)
        waitForDashboard(app)
        let nav = element(app, "nav.pro")
        XCTAssertTrue(nav.waitForExistence(timeout: 15), "nav.pro fehlt (\(prefix))")
        nav.tap()
        XCTAssertTrue(element(app, "screen.paywall").waitForExistence(timeout: 15), "Paywall öffnet nicht (\(prefix))")
        XCTAssertTrue(element(app, "paywall.plan.yearly").waitForExistence(timeout: 15), "Preise fehlen (\(prefix))")
        XCTAssertTrue(element(app, "paywall.plan.monthly").exists, "Monat fehlt (\(prefix))")
        XCTAssertTrue(element(app, "paywall.plan.lifetime").exists, "Lifetime fehlt (\(prefix))")
        XCTAssertTrue(element(app, "paywall.buy").isEnabled, "Kaufknopf gesperrt (\(prefix))")
        XCTAssertFalse(element(app, "paywall.ownedPlan").exists, "Paywall zeigt Pro statt Preise (\(prefix))")
        snap(app, "\(prefix)_07_paywall")
        app.terminate()
    }
}
