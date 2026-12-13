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
        ("clip-writing", "02-clip", "clip.share", false, 2),
        ("finder", "03-finder", "finder.clock", true, 6),
        ("develop-trails", "04-trails", "develop.picture", true, 2),
        ("develop-sparks", "05-fireworks", "develop.picture", true, 2),
        ("develop-silk", "06-silk", "develop.picture", true, 2),
        // Gratis-Ansicht: Schlösser zeigen, welche Modi zu Pro gehören. Keine Pro-Seite (Preise).
        ("home-lightPaint", "07-home", "home.ready", false, 2),
        ("shelf", "08-gallery", "shelf.item", true, 2),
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
                if entry.scene == "finder" {
                    // Bedienung muss ganz auf dem Bildschirm liegen (iPhone und iPad).
                    let screen = app.windows.firstMatch.frame
                    for id in ["finder.close", "finder.shutter", "finder.steadyBadge"] {
                        let control = app.descendants(matching: .any)[id].firstMatch
                        XCTAssertTrue(control.exists && screen.contains(control.frame), "\(id) außerhalb: \(control.frame)")
                    }
                }
                let shot = XCTAttachment(screenshot: app.screenshot())
                shot.name = "\(language)-\(entry.name)"
                shot.lifetime = .keepAlways
                add(shot)
                app.terminate()
            }
        }
    }
}
