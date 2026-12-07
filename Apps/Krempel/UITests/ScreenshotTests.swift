import XCTest

/// Store-Screenshots (DE + EN) aus echten Spielszenen. Vorbereitete Spielstände per -krempelScene
/// (nur Automation), Pro-Vorschau ohne Werbung. Läuft nur im Screenshot-Workflow (-only-testing);
/// app-ci überspringt diese Klasse.
final class ScreenshotTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 900
    }

    /// Szene → Anhang-Suffix, Wurzel-ID, Pro-Vorschau.
    private let scenes: [(scene: String, name: String, root: String, pro: Bool)] = [
        ("chain", "01-chain", "market.card", true),
        ("crate", "02-crate", "shop.root", true),
        ("stall", "03-stall", "stall.root", true),
        ("merchants", "04-merchants", "merchant.root", true),
        ("book", "05-book", "book.root", true),
        ("paywall", "06-paywall", "paywall.root", false),
    ]

    @MainActor
    func testCaptureStoreScreenshots() throws {
        for (language, locale) in [("de", "de_DE"), ("en", "en_US")] {
            for entry in scenes {
                let app = XCUIApplication()
                app.launchArguments += [
                    "-AppleLanguages", "(\(language))",
                    "-AppleLocale", locale,
                    "-krempelScreenshots",
                    "-krempelSeed", "20261207",
                    "-krempelScene", entry.scene,
                ]
                if entry.pro { app.launchArguments.append("-krempelProPreview") }
                app.launch()
                let root = app.descendants(matching: .any)[entry.root].firstMatch
                XCTAssertTrue(root.waitForExistence(timeout: 20), "\(entry.scene) lädt nicht (\(language))")
                if entry.scene == "paywall" {
                    _ = app.descendants(matching: .any)["paywall.price"].firstMatch.waitForExistence(timeout: 5)
                }
                sleep(1)
                snap(app, "\(language)-\(entry.name)")
                app.terminate()
            }
        }
    }

    @MainActor
    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
