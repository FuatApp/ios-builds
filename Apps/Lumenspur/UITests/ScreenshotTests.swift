import XCTest

/// Store-Bilder (DE + EN). Alle Bilder entstehen zur Laufzeit mit der App-Pipeline aus den mitgelieferten
/// Clips; der Sucher zeigt den echten Live-Aufbau mit einem Clip statt der Kamera (-lumenspurScene finder).
/// Läuft nur im Screenshot-Workflow (-only-testing), app-ci überspringt diese Klasse.
final class ScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 1200
    }

    /// Szene, Dateiname, Element, auf das gewartet wird, Pro-Vorschau, Wartezeit danach.
    private let scenes: [(scene: String, name: String, marker: String, pro: Bool, settle: UInt32)] = [
        ("develop-writing", "01-writing", "develop.picture", true, 2),
        ("finder", "02-finder", "finder.clock", true, 6),
        ("develop-trails", "03-trails", "develop.picture", true, 2),
        ("develop-sparks", "04-fireworks", "develop.picture", true, 2),
        ("develop-silk", "05-silk", "develop.picture", true, 2),
        ("home-lightPaint", "06-home", "home.ready", true, 2),
        ("shelf", "07-gallery", "shelf.item", true, 2),
        ("leaflet", "08-pro", "leaflet.buy", false, 2),
    ]

    @MainActor
    func testCaptureStoreScreenshots() throws {
        for (language, locale) in [("de", "de_DE"), ("en", "en_US")] {
            for entry in scenes {
                let app = XCUIApplication()
                app.launchArguments += ["-AppleLanguages", "(\(language))", "-AppleLocale", locale,
                                        "-lumenspurScreens", "-lumenspurScene", entry.scene]
                if entry.pro { app.launchArguments.append("-lumenspurPro") }
                app.launch()
                let marker = app.descendants(matching: .any)[entry.marker].firstMatch
                XCTAssertTrue(marker.waitForExistence(timeout: 180), "\(entry.scene) (\(language)) erscheint nicht")
                sleep(entry.settle)
                let shot = XCTAttachment(screenshot: app.screenshot())
                shot.name = "\(language)-\(entry.name)"
                shot.lifetime = .keepAlways
                add(shot)
                app.terminate()
            }
        }
    }
}
