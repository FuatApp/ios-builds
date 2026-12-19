import XCTest

/// Gemeinsame Helfer für Smoke- und Screenshot-Tests.
/// Vertrag (Accessibility-IDs): Screens `screen.<name>`, Navigation `nav.<name>`.
enum Screen: String, CaseIterable {
    case setup, widgets, trips, parking, settings, studio
}

extension XCTestCase {

    @MainActor
    func launchApp(arguments: [String], language: String = "en", locale: String = "en_US") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += arguments
        app.launchArguments += ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launch()
        return app
    }

    @MainActor
    func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor
    func waitForDashboard(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(app, "screen.dashboard").waitForExistence(timeout: 30),
                      "Dashboard lädt nicht", file: file, line: line)
    }

    /// Öffnet einen Screen über `nav.<name>` und wartet auf `screen.<name>`.
    @MainActor
    func open(_ screen: Screen, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let nav = element(app, "nav.\(screen.rawValue)")
        XCTAssertTrue(nav.waitForExistence(timeout: 15), "nav.\(screen.rawValue) fehlt", file: file, line: line)
        nav.tap()
        XCTAssertTrue(element(app, "screen.\(screen.rawValue)").waitForExistence(timeout: 15),
                      "screen.\(screen.rawValue) öffnet nicht", file: file, line: line)
    }

    /// Zurück zum Dashboard: Zurück-Knopf der Navigationsleiste, sonst Sheet nach unten wischen.
    /// Das Dashboard gilt als zurück, sobald `nav.setup` (nur dort sichtbar) wieder anfassbar ist.
    @MainActor
    func backToDashboard(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let marker = element(app, "nav.setup")
        for attempt in 0..<3 {
            let back = app.navigationBars.buttons["BackButton"]
            if attempt == 0, back.exists, back.isHittable {
                back.tap()
            } else if attempt == 1 {
                // Push-Navigation: Kantenwisch von links
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.5))
                from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
            } else {
                app.swipeDown() // Sheet
            }
            let dashboard = element(app, "screen.dashboard")
            if dashboard.waitForExistence(timeout: 5), marker.waitForExistence(timeout: 5), marker.isHittable {
                return
            }
        }
        XCTFail("Rückkehr zum Dashboard gelingt nicht", file: file, line: line)
    }
}
