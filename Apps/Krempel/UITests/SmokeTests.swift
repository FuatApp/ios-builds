import XCTest

/// UI-Smoke: ein ganzer Markttag (Kiste kaufen, auspacken, Stand legen per Tippen, Markt mit Feilschen,
/// Abend, nächster Tag), Paywall, Werbeplätze nur auf Start/Sammelbuch (Platzhalter), Pro-Vorschau ohne Werbung.
/// Läuft ohne Werbe-SDK (-krempelUITest) mit festem Seed.
final class SmokeTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-krempelUITest", "-krempelSeed", "7"] + extra
        app.launch()
        return app
    }

    @MainActor
    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    /// Tippt ein Element an und scrollt vorher, falls es außerhalb des Bildschirms liegt.
    @MainActor
    private func tap(_ app: XCUIApplication, _ id: String, timeout: TimeInterval = 8) {
        let target = el(app, id)
        XCTAssertTrue(target.waitForExistence(timeout: timeout), "\(id) fehlt")
        var tries = 0
        while !target.isHittable, tries < 6 {
            app.swipeUp()
            tries += 1
        }
        target.tap()
    }

    @MainActor
    func testWholeMarketDay() throws {
        let app = launch()
        XCTAssertTrue(el(app, "start.root").waitForExistence(timeout: 15))
        tap(app, "start.newRun")
        tap(app, "merchant.hilde")
        tap(app, "merchant.go")

        // Einkauf: erste bezahlbare Kiste.
        XCTAssertTrue(el(app, "shop.root").waitForExistence(timeout: 8))
        XCTAssertTrue(el(app, "shop.odds").exists, "Quoten müssen offen dastehen")
        var bought = false
        for i in 0 ..< 3 {
            let crate = el(app, "shop.crate.\(i)")
            if crate.exists, crate.isEnabled {
                tap(app, "shop.crate.\(i)")
                bought = true
                break
            }
        }
        XCTAssertTrue(bought, "Keine Kiste bezahlbar")

        // Auspacken: ein Stück per Tippen aufreißen, dann den Rest.
        XCTAssertTrue(el(app, "unpack.root").waitForExistence(timeout: 5))
        tap(app, "unpack.piece.0")
        if el(app, "unpack.all").exists { tap(app, "unpack.all") }
        tap(app, "unpack.done")

        tap(app, "shop.done")

        // Stand: Tippen-zum-Legen (Lager → Feld 4), danach automatisch auffüllen.
        XCTAssertTrue(el(app, "stall.root").waitForExistence(timeout: 5))
        tap(app, "stall.stock.0")
        tap(app, "stall.cell.4")
        XCTAssertTrue(el(app, "stall.cell.4").exists)
        tap(app, "stall.auto")
        tap(app, "stall.open")

        // Markt: feilschen, bis keine Kundschaft mehr kommt.
        XCTAssertTrue(el(app, "market.root").waitForExistence(timeout: 5))
        var rounds = 0
        var insisted = false
        while rounds < 30 {
            rounds += 1
            if el(app, "market.insist").exists, !insisted {
                tap(app, "market.insist")
                insisted = true
            } else if el(app, "market.accept").exists {
                tap(app, "market.accept")
            } else if el(app, "market.next").exists {
                tap(app, "market.next")
            } else {
                break
            }
        }
        tap(app, "market.close")

        // Abend → nächster Markttag.
        XCTAssertTrue(el(app, "evening.root").waitForExistence(timeout: 5))
        XCTAssertTrue(el(app, "evening.summary").exists)
        tap(app, "evening.next")
        XCTAssertTrue(el(app, "shop.root").waitForExistence(timeout: 5), "Tag 2 beginnt mit dem Einkauf")

        // Zurück zum Start: Lauf ist gesichert und lässt sich fortsetzen.
        tap(app, "run.home")
        XCTAssertTrue(el(app, "start.continue").waitForExistence(timeout: 5))
        tap(app, "start.continue")
        XCTAssertTrue(el(app, "shop.root").waitForExistence(timeout: 5))
    }

    @MainActor
    func testPaywallFromSettings() throws {
        let app = launch()
        XCTAssertTrue(el(app, "start.root").waitForExistence(timeout: 15))
        tap(app, "start.settings")
        tap(app, "settings.pro")
        XCTAssertTrue(el(app, "paywall.root").waitForExistence(timeout: 8))
        XCTAssertTrue(el(app, "paywall.price").waitForExistence(timeout: 5), "Preis aus StoreKit fehlt")
        XCTAssertTrue(el(app, "paywall.restore").exists)
        XCTAssertTrue(el(app, "paywall.eula").exists)
        XCTAssertTrue(el(app, "paywall.privacy").exists)
        XCTAssertFalse(el(app, "hoarding.banner").exists, "Keine Werbung auf der Paywall")
        tap(app, "paywall.close")
        XCTAssertTrue(el(app, "start.root").waitForExistence(timeout: 5))
    }

    @MainActor
    func testAdSlotOnlyOnStartAndBook() throws {
        let app = launch(["-krempelAdSlot"])
        XCTAssertTrue(el(app, "start.root").waitForExistence(timeout: 15))
        // Erst der neutrale Hinweis mit nur einem Knopf „Weiter“, keine eigene Ja/Nein-Frage.
        XCTAssertTrue(el(app, "hoarding.ask").waitForExistence(timeout: 5))
        XCTAssertFalse(el(app, "hoarding.ask.tailored").exists, "Keine eigene Ja/Nein-Frage")
        XCTAssertFalse(el(app, "hoarding.ask.plain").exists, "Keine eigene Ja/Nein-Frage")
        tap(app, "hoarding.ask.continue")
        XCTAssertTrue(el(app, "hoarding.banner").waitForExistence(timeout: 5), "Banner auf dem Start")

        tap(app, "start.book")
        XCTAssertTrue(el(app, "book.root").waitForExistence(timeout: 5))
        XCTAssertTrue(el(app, "hoarding.banner").exists, "Banner im Sammelbuch")
        tap(app, "book.back")

        tap(app, "start.newRun")
        XCTAssertTrue(el(app, "merchant.root").waitForExistence(timeout: 5))
        XCTAssertFalse(el(app, "hoarding.banner").exists, "Kein Banner in der Händlerwahl")
        tap(app, "merchant.go")
        XCTAssertTrue(el(app, "shop.root").waitForExistence(timeout: 5))
        XCTAssertFalse(el(app, "hoarding.banner").exists, "Kein Banner im Spielfeld")
        XCTAssertFalse(el(app, "hoarding.ask").exists)
        tap(app, "shop.done")
        XCTAssertTrue(el(app, "stall.root").waitForExistence(timeout: 5))
        XCTAssertFalse(el(app, "hoarding.banner").exists, "Kein Banner am Stand")
    }

    @MainActor
    func testProPreviewHasNoAdSlot() throws {
        let app = launch(["-krempelAdSlot", "-krempelProPreview"])
        XCTAssertTrue(el(app, "start.root").waitForExistence(timeout: 15))
        sleep(1)
        XCTAssertFalse(el(app, "hoarding.ask").exists, "Pro: kein Werbe-Hinweis")
        XCTAssertFalse(el(app, "hoarding.banner").exists, "Pro: kein Banner")
        XCTAssertFalse(el(app, "start.pro").exists)
        tap(app, "start.book")
        XCTAssertTrue(el(app, "book.root").waitForExistence(timeout: 5))
        XCTAssertFalse(el(app, "hoarding.banner").exists)
    }

    @MainActor
    func testUnlockCardLeadsToPaywall() throws {
        let app = launch(["-krempelScene", "unlock"])
        guard el(app, "end.root").waitForExistence(timeout: 15) else {
            throw XCTSkip("Kein Seed mit bezahlter Akt-1-Miete")
        }
        XCTAssertTrue(el(app, "unlock.card").exists)
        XCTAssertTrue(el(app, "unlock.rent").exists)
        tap(app, "unlock.cta")
        XCTAssertTrue(el(app, "paywall.root").waitForExistence(timeout: 8))
    }
}
