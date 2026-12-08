import MurmelCore
import XCTest
@testable import Murmelwerk

/// Freischaltung und Spielstand: Welt 1 der Reihe nach, Welten 2 und 3 nur mit Pro, Bau bleibt erhalten.
@MainActor
final class WerkbuchTests: XCTestCase {

    func testWeltEinsDerReiheNach() throws {
        let buch = Werkbuch(fluechtig: true)
        let w1 = Levelregal.welt(1)
        XCTAssertTrue(buch.offen(w1[0], pro: false))
        XCTAssertFalse(buch.offen(w1[1], pro: false))
        buch.eintragen(w1[0].id, sterne: 1)
        XCTAssertTrue(buch.offen(w1[1], pro: false))
        XCTAssertEqual(buch.naechstes(pro: false)?.id, w1[1].id)
    }

    func testWeltZweiNurMitPro() throws {
        let buch = Werkbuch(fluechtig: true)
        let erstes = try XCTUnwrap(Levelregal.welt(2).first)
        XCTAssertFalse(buch.offen(erstes, pro: false))
        XCTAssertTrue(buch.offen(erstes, pro: true))
    }

    func testBestesErgebnisBleibt() {
        let buch = Werkbuch(fluechtig: true)
        XCTAssertTrue(buch.eintragen("w1-01", sterne: 3))
        XCTAssertFalse(buch.eintragen("w1-01", sterne: 1))
        XCTAssertEqual(buch.sterne("w1-01"), 3)
    }

    func testRundeSetztDrehtUndNimmtZurueck() throws {
        let plan = try XCTUnwrap(Levelregal.plan("w1-05"))
        let runde = Tischrunde(plan: plan)
        let platz = 0
        var frei: (Double, Double)?
        suche: for y in stride(from: 480.0, through: 200, by: -20) {
            for x in stride(from: 80.0, through: 280, by: 20) {
                let probe = Setzling(teil: plan.vorrat[platz].teil, x: x, y: y, dreh: 0)
                if runde.darfSetzen(probe) {
                    frei = (x, y)
                    break suche
                }
            }
        }
        let ort = try XCTUnwrap(frei)
        XCTAssertTrue(runde.setze(platz: platz, bei: ort))
        XCTAssertTrue(runde.belegt(platz))
        XCTAssertFalse(runde.setze(platz: platz, bei: (100, 100)), "Vorratsplatz schon belegt")
        runde.drehe(2)
        XCTAssertTrue([0, 2].contains(runde.gesetzt.first?.dreh ?? -1))
        while runde.kannRueckgaengig { runde.rueckgaengig() }
        XCTAssertTrue(runde.stuecke.isEmpty)
    }

    func testReferenzImSpielLoestLevel() throws {
        let plan = try XCTUnwrap(Levelregal.plan("w1-01"))
        let runde = Tischrunde(plan: plan)
        runde.uebernehmeReferenz(alle: true)
        runde.los()
        var uhr = Date()
        for _ in 0..<4000 {
            uhr = uhr.addingTimeInterval(1.0 / 60.0)
            runde.takt(uhr)
            if case .fertig = runde.gang { break }
        }
        guard case .fertig(let urteil) = runde.gang else { return XCTFail("Lauf endet nicht") }
        XCTAssertEqual(urteil.sterne, 3)
    }
}
