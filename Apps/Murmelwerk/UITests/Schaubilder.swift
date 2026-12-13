import XCTest

/// Store-Bilder (DE + EN) aus echten Spielszenen, vorbereitet über -murmelSchaubild -murmelSzene.
/// Läuft nur im Workflow murmelwerk-screenshots (app-ci überspringt Klassen namens ScreenshotTests nicht,
/// daher prüft dieser Test die Umgebungsvariable MURMELWERK_SCHAUBILD und überspringt sich sonst).
final class Schaubilder: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 900
        try XCTSkipUnless(ProcessInfo.processInfo.environment["MURMELWERK_SCHAUBILD"] == "1",
                          "nur im Screenshot-Workflow")
    }

    /// Szene, Nummer_Name, Element, auf das gewartet wird, Pro-Vorschau.
    private let szenen: [(szene: String, name: String, warte: String, pro: Bool)] = [
        ("lauf", "01_bahn", "tisch.brett", true),
        ("bau", "02_bauen", "tisch.vorrat", true),
        ("karte", "03_welten", "karte.root", true),
        ("ergebnis", "04_sterne", "urteil.root", true),
        ("wiese", "05_freibauen", "wiese.root", true),
        ("versand", "06_verschicken", "versand.karte", true),
        ("post", "07_post", "vorspiel.weiterbauen", false),
    ]

    @MainActor
    func testStoreBilder() throws {
        for (sprache, gebiet) in [("de", "de_DE"), ("en", "en_US")] {
            for eintrag in szenen {
                let app = XCUIApplication()
                app.launchArguments += ["-AppleLanguages", "(\(sprache))", "-AppleLocale", gebiet,
                                        "-murmelSchaubild", "-murmelSzene", eintrag.szene]
                if eintrag.pro { app.launchArguments.append("-murmelVollversion") }
                app.launch()
                let ziel = app.descendants(matching: .any)[eintrag.warte].firstMatch
                XCTAssertTrue(ziel.waitForExistence(timeout: 30), "\(eintrag.szene) (\(sprache))")
                sleep(eintrag.szene == "ergebnis" ? 3 : 2)
                let bild = XCTAttachment(screenshot: app.screenshot())
                bild.name = "\(sprache)_\(eintrag.name)"
                bild.lifetime = .keepAlways
                add(bild)
                app.terminate()
            }
        }
    }
}
