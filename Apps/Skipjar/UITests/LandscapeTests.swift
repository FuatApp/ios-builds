import UIKit
import XCTest

/// iPad im Querformat: Glas, Begleiter und Kaufseite bleiben bedienbar (Review-Prüfer 12.12.2026).
/// Läuft nur auf dem iPad (Workflow skipjar-landscape); auf dem iPhone übersprungen, die App ist dort nur Hochformat.
/// Anhänge `landscape_<nn>_<name>` zur Sichtprüfung.
final class LandscapeTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "nur iPad")
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    func testLandscapeJarBuddyAndPro() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["-skipjarUITest", "-skipjarShowcase", "-skipjarDay", "2027-01-17",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft

        func tab(_ name: String) {
            let button = app.buttons[name].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 10), "Tab \(name)")
            button.tap()
        }

        // Glas: Teilen sofort sichtbar, Drang-Knopf erreichbar (notfalls nach Scrollen).
        let share = app.buttons["jar.share"]
        XCTAssertTrue(share.waitForExistence(timeout: 15))
        XCTAssertTrue(share.isHittable, "Teilen im Querformat frei")
        snap(app, 1, "jar")
        let urge = app.buttons["jar.urge"]
        if !urge.isHittable { app.swipeUp() }
        XCTAssertTrue(urge.isHittable, "Drang-Knopf im Querformat erreichbar")

        // Begleiter: Starter, Antwort, Eingabe frei.
        tab("Buddy")
        let starter = app.buttons["buddy.starter.party"]
        XCTAssertTrue(starter.waitForExistence(timeout: 5))
        XCTAssertTrue(starter.isHittable, "Starter frei")
        starter.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "buddy.line.reply").firstMatch.waitForExistence(timeout: 10))
        let orientation = XCUIDevice.shared.orientation
        XCTAssertTrue(orientation == .landscapeLeft || orientation == .landscapeRight, "Querformat aktiv")
        let input = app.descendants(matching: .any).matching(identifier: "buddy.input").firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        XCTAssertTrue(input.isHittable, "Eingabe im Querformat frei")
        snap(app, 2, "buddy")

        // Kaufseite: Kaufknopf, Wiederherstellen und Schließen ohne Scrollen.
        tab("More")
        let pro = app.buttons["more.pro"]
        XCTAssertTrue(pro.waitForExistence(timeout: 5))
        pro.tap()
        let buy = app.buttons["pro.buy"]
        XCTAssertTrue(buy.waitForExistence(timeout: 10))
        XCTAssertTrue(buy.isHittable, "Kaufknopf im Querformat ohne Scrollen")
        XCTAssertTrue(app.buttons["pro.restore"].isHittable, "Wiederherstellen frei")
        XCTAssertTrue(app.buttons["pro.close"].isHittable, "Schließen frei")
        snap(app, 3, "pro")
    }

    private func snap(_ app: XCUIApplication, _ number: Int, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = String(format: "landscape_%02d_%@", number, name)
        shot.lifetime = .keepAlways
        add(shot)
    }
}
