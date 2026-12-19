import XCTest

/// Erzeugt die Store-Screenshots (EN + DE) mit Demo-Daten (`-uiScreenshots`).
/// Läuft NUR im `doughy-screenshots`-Workflow (-only-testing), nicht in der normalen CI.
/// Der Store ist in Screenshot-Läufen in-memory — der EN-Seed überlebt den DE-Lauf nicht.
final class ScreenshotTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Zwei Sprachen x sieben Motive: großzügiges, aber festes Budget (-test-timeouts-enabled).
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
            app.launch()

            // 1. Starter-Home: Herbert (2 Jahre), glücklich, Countdown live.
            let feedButton = app.buttons["starter.feed.button"]
            XCTAssertTrue(feedButton.waitForExistence(timeout: 15),
                          "Demo-Starter lädt nicht (\(locale)).")
            sleep(1)
            snap(app, "\(locale)_01_starter")

            // 2. Füttern-Sheet (Ratio-Stepper, Mehlsorte, Verdoppelt-Toggle).
            feedButton.tap()
            if app.buttons["feed.form.save"].waitForExistence(timeout: 5) {
                sleep(1)
                snap(app, "\(locale)_02_feed")
                app.swipeDown(velocity: .fast)
                sleep(1)
            }

            // 3. Backen-Galerie (6 Demo-Brote mit Fotos).
            app.tabBars.buttons.element(boundBy: 1).tap()
            let bakeRow = app.descendants(matching: .any)["bake.row"].firstMatch
            if bakeRow.waitForExistence(timeout: 10) {
                snap(app, "\(locale)_03_bakes")
            }

            // 4. Rechner (Live-Ergebnis-Karte).
            app.tabBars.buttons.element(boundBy: 2).tap()
            if app.buttons["calc.saveAsBake"].waitForExistence(timeout: 10) {
                sleep(1)
                snap(app, "\(locale)_04_calculator")
            }

            // 5. Share-Card (freies Geburtstags-Design).
            app.tabBars.buttons.element(boundBy: 0).tap()
            let share = app.buttons["starter.home.share"]
            if share.waitForExistence(timeout: 5) {
                share.tap()
                if app.descendants(matching: .any)["share.design.picker"].firstMatch
                    .waitForExistence(timeout: 5) {
                    sleep(1)
                    snap(app, "\(locale)_05_shareCard")
                }
                app.swipeDown(velocity: .fast)
                sleep(1)
            }

            // 6. Paywall über den Pro-Gate am Plus-Button — Abo-Review-Screenshot (2.1(b)).
            let addStarter = app.buttons["starter.home.add"]
            if addStarter.waitForExistence(timeout: 5) {
                addStarter.tap()
                sleep(2)
                snap(app, "\(locale)_06_paywall")
                app.swipeDown(velocity: .fast)
                sleep(1)
            }

            app.terminate()

            // 7. Hungriger Starter (Sprechblase „Füttere mich!") — der emotionale Kern.
            // Frischer Launch mit Zusatz-Argument: Demo-Seed setzt die Fütterung überfällig.
            let hungry = XCUIApplication()
            hungry.launchArguments += [
                "-AppleLanguages", "(\(language))",
                "-AppleLocale", locale.replacingOccurrences(of: "-", with: "_"),
                "-uiScreenshots",
                "-uiScreenshotsHungry",
                "-studio.onboarding.completed", "YES",
            ]
            hungry.launch()
            let hungryFeed = hungry.buttons["starter.feed.button"]
            XCTAssertTrue(hungryFeed.waitForExistence(timeout: 15),
                          "Hungriger Demo-Starter lädt nicht (\(locale)).")
            sleep(1)
            snap(hungry, "\(locale)_07_hungry")
            hungry.terminate()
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
