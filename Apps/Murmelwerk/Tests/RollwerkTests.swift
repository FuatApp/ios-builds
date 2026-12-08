import MurmelCore
import XCTest

/// Level-Gate und Physik: jede Referenzlösung bringt 3 Sterne, ohne Teile gibt es keinen Stern,
/// gleiche Eingabe = gleiche Bahn, Ergebnisse gleich wie die Python-Referenz (tools/murmel_sim.py).
final class RollwerkTests: XCTestCase {

    func testSechzigLevelInDreiWelten() {
        XCTAssertEqual(Levelregal.alle.count, 60)
        for welt in 1...3 {
            let plaene = Levelregal.welt(welt)
            XCTAssertEqual(plaene.count, 20, "Welt \(welt)")
            XCTAssertEqual(plaene.map(\.nr), Array(1...20), "Welt \(welt) lückenlos")
        }
        XCTAssertEqual(Set(Levelregal.alle.map(\.id)).count, 60, "IDs eindeutig")
    }

    func testJedeReferenzloesungBringtDreiSterne() {
        for plan in Levelregal.alle {
            let referenz = plan.referenz
            XCTAssertLessThanOrEqual(referenz.count, plan.par, plan.id)
            for i in referenz.indices {
                XCTAssertTrue(Bauplatz.erlaubt(referenz[i], in: plan, neben: Array(referenz[..<i])),
                              "\(plan.id): Teil \(i) der Lösung verletzt die Platzregeln")
            }
            let urteil = Urteil.pruefen(plan, referenz)
            XCTAssertEqual(urteil.sterne, 3, "\(plan.id): Referenzlösung bringt \(urteil.sterne) Sterne")
        }
    }

    func testOhneTeileIstKeinLevelLoesbar() {
        for plan in Levelregal.alle {
            XCTAssertEqual(Urteil.pruefen(plan, []).sterne, 0, "\(plan.id) ist ohne Teile lösbar")
        }
    }

    func testJederVorratsplatzHoechstensEinmalInDerLoesung() {
        for plan in Levelregal.alle {
            let plaetze = plan.loesung.map(\.vorrat)
            XCTAssertEqual(Set(plaetze).count, plaetze.count, plan.id)
            XCTAssertTrue(plaetze.allSatisfy { $0 >= 0 && $0 < plan.vorrat.count }, plan.id)
        }
    }

    func testMelodieLevelHabenLiedUndTonfolge() {
        let lieder = Levelregal.alle.filter { $0.melodie != nil }
        XCTAssertGreaterThanOrEqual(lieder.count, 10)
        for plan in lieder {
            XCTAssertNotNil(plan.lied, plan.id)
            XCTAssertGreaterThanOrEqual(plan.melodie?.count ?? 0, 3, plan.id)
        }
    }

    func testGleicheEingabeGleicheBahn() throws {
        let plan = try XCTUnwrap(Levelregal.plan("w3-07"))
        let a = Rollwerk(plan: plan, gesetzt: plan.referenz).laufen()
        let b = Rollwerk(plan: plan, gesetzt: plan.referenz).laufen()
        XCTAssertEqual(a.schritt, b.schritt)
        XCTAssertEqual(a.klaenge, b.klaenge)
        for (x, y) in zip(a.kugeln, b.kugeln) {
            XCTAssertEqual(x.x, y.x)
            XCTAssertEqual(x.y, y.y)
        }
    }

    func testParitaetMitPythonReferenz() throws {
        let url = try XCTUnwrap(Bundle(for: RollwerkTests.self).url(forResource: "parity", withExtension: "json"))
        let faelle = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(faelle.count, 4)
        for fall in faelle {
            let id = try XCTUnwrap(fall["id"] as? String)
            let plan = try XCTUnwrap(Levelregal.plan(id))
            let werk = Rollwerk(plan: plan, gesetzt: plan.referenz)
            let bilder = fall["frames"] as? [String: [[Double]]] ?? [:]
            while !werk.fertig {
                werk.schrittVor()
                if let erwartet = bilder[String(werk.schritt)] {
                    XCTAssertEqual(werk.kugeln.count, erwartet.count, "\(id) Schritt \(werk.schritt)")
                    for (k, e) in zip(werk.kugeln, erwartet) {
                        XCTAssertEqual(k.x, e[0], accuracy: 1e-6, "\(id) x @\(werk.schritt)")
                        XCTAssertEqual(k.y, e[1], accuracy: 1e-6, "\(id) y @\(werk.schritt)")
                        XCTAssertEqual(k.vx, e[2], accuracy: 1e-6, "\(id) vx @\(werk.schritt)")
                        XCTAssertEqual(k.vy, e[3], accuracy: 1e-6, "\(id) vy @\(werk.schritt)")
                    }
                }
            }
            XCTAssertEqual(werk.schritt, fall["steps"] as? Int, id)
            let toene = (fall["rings"] as? [[Int]] ?? []).map { $0[1] }
            XCTAssertEqual(werk.klaenge.map(\.ton), toene, id)
        }
    }

    // MARK: Physik im Kleinen

    private func probe(_ teile: [Setzling] = [], murmeln: [Int] = [0], x: Double = 180, y: Double = 400,
                       vx: Double = 0, glocken: [Bahnplan.Glocke] = [], schalen: [Bahnplan.Schale] = []) -> Bahnplan {
        Bahnplan(id: "probe", welt: 1, nr: 0, start: .init(x: x, y: y, vx: vx, vy: 0, murmeln: murmeln),
                 schalen: schalen, glocken: glocken, fest: teile)
    }

    func testMurmelBleibtAufFlacherRampeLiegen() {
        let plan = probe([Setzling(teil: .rampe, x: 180, y: 300, dreh: 0)])
        let werk = Rollwerk(plan: plan, gesetzt: [])
        werk.schritte(240 * 3)
        let k = werk.kugeln[0]
        XCTAssertEqual(k.y, 300 + Rollwerk.radius, accuracy: 0.5, "liegt auf der Planke")
        XCTAssertLessThan(abs(k.vy), 1)
    }

    func testMurmelRolltSchraegeRampeHinab() {
        let plan = probe([Setzling(teil: .rampe, x: 180, y: 300, dreh: 22)])
        let werk = Rollwerk(plan: plan, gesetzt: [])
        werk.schritte(240)
        XCTAssertGreaterThan(werk.kugeln[0].x, 185, "rollt bei −30° nach rechts")
    }

    func testTrampolinGewinntKeineEnergie() {
        let plan = probe([Setzling(teil: .trampolin, x: 180, y: 100, dreh: 0)], y: 300)
        let werk = Rollwerk(plan: plan, gesetzt: [])
        var hoechste = 0.0
        var unten = false
        for _ in 0..<(240 * 6) {
            werk.schrittVor()
            guard let k = werk.kugeln.first, k.lebt else { break }
            if k.y < 130 { unten = true }
            if unten { hoechste = max(hoechste, k.y) }
        }
        XCTAssertTrue(unten)
        // Abwurf aus 300 und Mindestschwung 520: höher als ~ 100 + 520²/(2·980) + Reserve darf es nicht gehen.
        XCTAssertLessThan(hoechste, 100 + 520 * 520 / 1960 + 120)
    }

    func testGlockeKlingtEinmalJeMurmel() {
        let plan = probe(murmeln: [0, 1], y: 500, glocken: [.init(x: 180, y: 300, ton: 4)])
        let werk = Rollwerk(plan: plan, gesetzt: []).laufen()
        XCTAssertEqual(werk.klaenge.filter { $0.quelle == 1000 }.count, 2)
        XCTAssertEqual(werk.getroffeneGlocken, [0])
    }

    func testSchaleFaengtUndFarbeZaehlt() {
        let rot = probe(murmeln: [0], y: 300, schalen: [.init(x: 180, y: 40, farbe: 0)])
        XCTAssertEqual(Urteil.pruefen(rot, []).sterne, 3)
        let blau = probe(murmeln: [1], y: 300, schalen: [.init(x: 180, y: 40, farbe: 0)])
        XCTAssertEqual(Urteil.pruefen(blau, []).sterne, 0, "blaue Murmel in roter Schale zählt nicht")
    }

    func testWeicheWechseltJeMurmel() {
        let plan = probe([Setzling(teil: .weiche, x: 180, y: 300, dreh: 0)], murmeln: [0, 1], y: 420)
        let werk = Rollwerk(plan: plan, gesetzt: []).laufen()
        let richtungen = werk.kugeln.map { $0.x > 180 }
        XCTAssertEqual(richtungen.count, 2)
        XCTAssertNotEqual(richtungen[0], richtungen[1], "zweite Murmel nimmt die andere Seite")
    }

    func testFoerderbandTraegtMurmel() {
        let plan = probe([Setzling(teil: .band, x: 180, y: 300, dreh: 0)], y: 330)
        let werk = Rollwerk(plan: plan, gesetzt: [])
        werk.schritte(240)
        XCTAssertGreaterThan(werk.kugeln[0].vx, 100, "Band schiebt nach rechts")
    }

    func testMelodieFolge() {
        XCTAssertTrue(Urteil.folgt([0, 1, 2], in: [0, 5, 1, 1, 2]))
        XCTAssertFalse(Urteil.folgt([0, 1, 2], in: [2, 1, 0]))
        XCTAssertTrue(Urteil.folgt([], in: []))
    }

    // MARK: Platzregeln

    func testPlatzRegeln() {
        let plan = probe(schalen: [.init(x: 100, y: 40, farbe: -1)])
        XCTAssertTrue(Bauplatz.erlaubt(Setzling(teil: .rampe, x: 200, y: 200, dreh: 0), in: plan, neben: []))
        XCTAssertFalse(Bauplatz.erlaubt(Setzling(teil: .rampe, x: 20, y: 200, dreh: 0), in: plan, neben: []),
                       "ragt aus dem Brett")
        XCTAssertFalse(Bauplatz.erlaubt(Setzling(teil: .rampe, x: 100, y: 50, dreh: 0), in: plan, neben: []),
                       "liegt in der Schale")
        let erstes = Setzling(teil: .rampe, x: 200, y: 200, dreh: 0)
        XCTAssertFalse(Bauplatz.erlaubt(Setzling(teil: .rampe, x: 200, y: 200, dreh: 6), in: plan, neben: [erstes]),
                       "kreuzt ein anderes Teil")
        XCTAssertFalse(Bauplatz.erlaubt(Setzling(teil: .rampe, x: 180, y: 400, dreh: 0), in: plan, neben: []),
                       "liegt auf der Startrinne")
    }

    func testDrehtafelExaktSymmetrisch() {
        for k in 0..<12 {
            let (c, s) = Drehtafel.werte[k]
            let (c2, s2) = Drehtafel.werte[k + 12]
            XCTAssertEqual(c, -c2)
            XCTAssertEqual(s, -s2)
            XCTAssertEqual(c * c + s * s, 1, accuracy: 1e-15)
        }
    }

    func testVorschauZeigtBahn() throws {
        let plan = try XCTUnwrap(Levelregal.plan("w1-01"))
        XCTAssertGreaterThan(Flugvorschau.bahn(plan, []).count, 10)
    }
}
