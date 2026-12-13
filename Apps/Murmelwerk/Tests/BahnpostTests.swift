import CoreImage
import MurmelCore
import XCTest
@testable import Murmelwerk

/// Bahnpost 1.1: Briefe schreiben und lesen, manipulierte Links, Karte mit QR-Code, Regal, alte Spielstände.
/// Fixture aus tools/murmelwerk_bahnpost.py: dieselben Briefe und Läufe liefert auch die Webseite murmelwerk/b.html.
@MainActor
final class BahnpostTests: XCTestCase {
    private struct Heil: Decodable {
        let brief: String
        let teile: [Setzling]
        let schritte: Int
        let klaenge: [[Int]]
        let ende: [[Double]]
    }

    private struct Probe: Decodable {
        let heil: [Heil]
        let kaputt: [String: String]
        let neuer: String
    }

    private func probe() throws -> Probe {
        let ort = try XCTUnwrap(Bundle(for: BahnpostTests.self).url(forResource: "bahnpost", withExtension: "json"))
        return try JSONDecoder().decode(Probe.self, from: Data(contentsOf: ort))
    }

    private let rampe = Setzling(teil: .rampe, x: 180, y: 400, dreh: 0)

    // MARK: Brief

    func testBriefeWieInPython() throws {
        for b in try probe().heil {
            XCTAssertEqual(Bahnbrief.schreiben(b.teile), b.brief)
            XCTAssertEqual(try Bahnbrief.lesen(b.brief).get(), b.teile)
            XCTAssertEqual(try Bahnbrief.lesen(b.brief.uppercased()).get(), b.teile, "Großschreibung schadet nicht")
        }
    }

    func testEmpfaengerHoertDieselbeBahn() throws {
        for b in try probe().heil {
            let werk = Rollwerk(plan: Wiesenbrett.plan, gesetzt: try Bahnbrief.lesen(b.brief).get()).laufen()
            XCTAssertEqual(werk.schritt, b.schritte)
            XCTAssertEqual(werk.klaenge.map { [$0.schritt, $0.ton, $0.quelle] }, b.klaenge)
            for (kugel, ende) in zip(werk.kugeln, b.ende) {
                XCTAssertEqual(kugel.x, ende[0], accuracy: 1e-9)
                XCTAssertEqual(kugel.y, ende[1], accuracy: 1e-9)
            }
        }
    }

    func testKaputteUndGefaelschteBriefeWerdenAbgelehnt() throws {
        let probe = try probe()
        for (name, wort) in probe.kaputt {
            XCTAssertEqual(Bahnbrief.lesen(wort), .failure(.unleserlich), name)
        }
        XCTAssertEqual(Bahnbrief.lesen(probe.neuer), .failure(.neuereFassung))
    }

    func testJederEinzelneTippfehlerFaelltAuf() throws {
        let brief = Array(try XCTUnwrap(probe().heil.first).brief)
        for i in brief.indices {
            for zeichen in "23456789abcdefghijkmnpqrstuvwxyz" where zeichen != brief[i] {
                var falsch = brief
                falsch[i] = zeichen
                if case .success = Bahnbrief.lesen(String(falsch)) { XCTFail("Stelle \(i): \(zeichen)") }
            }
        }
    }

    func testZufallstextStuerztNieAb() {
        var zustand: UInt32 = 7
        func wuerfel(_ n: Int) -> Int {
            zustand = zustand &* 1_103_515_245 &+ 12_345
            return Int(zustand >> 8) % n
        }
        let alphabet = Array("23456789abcdefghijkmnpqrstuvwxyz01lo%/#?ä-_ ")
        for _ in 0..<3000 {
            let wort = String((0..<wuerfel(400)).map { _ in alphabet[wuerfel(alphabet.count)] })
            if case .success = Bahnbrief.lesen(wort) { XCTFail("zufällig angenommen: \(wort)") }
        }
    }

    func testObergrenzeUndLinklaenge() throws {
        XCTAssertNil(Bahnbrief.schreiben([]))
        XCTAssertNil(Bahnbrief.schreiben([rampe, rampe]), "zwei Teile am selben Ort")
        var krumm = rampe
        krumm.x = 183
        XCTAssertNil(Bahnbrief.schreiben([krumm]), "nicht auf dem Raster")
        krumm.x = .nan
        XCTAssertNil(Bahnbrief.schreiben([krumm]))

        // Dicht gepackte Klangbretter: 80 passen in einen Link, 81 nicht.
        var dicht: [Setzling] = []
        for y in stride(from: 10.0, through: 590, by: 10) {
            for x in stride(from: 40.0, through: 320, by: 70) where dicht.count < 81 {
                let brett = Setzling(teil: .klangbrett, x: x, y: y, dreh: 0, ton: 7)
                if Bauplatz.erlaubt(brett, in: Wiesenbrett.plan, neben: dicht) { dicht.append(brett) }
            }
        }
        XCTAssertEqual(dicht.count, 81)
        XCTAssertNil(Bahnpost.adresse(dicht))
        let voll = Array(dicht.prefix(Bahnbrief.hoechstzahl))
        let adresse = try XCTUnwrap(Bahnpost.adresse(voll))
        XCTAssertEqual(adresse.absoluteString.count, 440, "längster möglicher Link")
        XCTAssertEqual(Bahnpost.oeffnen(adresse), .bahn(voll))
        XCTAssertLessThan(try XCTUnwrap(Bahnpost.adresse(Schaubild.postbahn)).absoluteString.count, 100)
    }

    // MARK: Adresse

    func testBeideAdressformenUndFremde() throws {
        let brief = try XCTUnwrap(Bahnbrief.schreiben(Schaubild.postbahn))
        func auf(_ text: String) -> Bahnpost.Zustellung? { URL(string: text).flatMap(Bahnpost.oeffnen) }
        XCTAssertEqual(auf("murmelwerk://bahn/" + brief), .bahn(Schaubild.postbahn))
        XCTAssertEqual(auf("MURMELWERK://BAHN/" + brief.uppercased()), .bahn(Schaubild.postbahn))
        XCTAssertEqual(auf(Bahnpost.webseite + "#" + brief), .bahn(Schaubild.postbahn))
        XCTAssertEqual(auf(Bahnpost.webseite + "?utm=x#" + brief), .bahn(Schaubild.postbahn))
        for kaputt in ["murmelwerk://bahn", "murmelwerk://bahn/", "murmelwerk://bahn/" + brief + "/x", "murmelwerk://bahn/%00%FF",
                       Bahnpost.webseite, Bahnpost.webseite + "#"] {
            XCTAssertEqual(auf(kaputt), .mangel(.unleserlich), kaputt)
        }
        for fremd in ["murmelwerk://kasse/" + brief, "https://example.com/murmelwerk/b.html#" + brief,
                      "http://fuatapp.github.io/appsjedewoche-legal/murmelwerk/b.html#" + brief, "krempel://bahn/" + brief] {
            XCTAssertNil(auf(fremd), fremd)
        }
    }

    func testProTeileWerdenEhrlichGenannt() throws {
        let gemischt = [Setzling(teil: .wippe, x: 100, y: 450, dreh: 0), rampe, Setzling(teil: .klangbrett, x: 180, y: 100, dreh: 0, ton: 3)]
        XCTAssertEqual(Bahnpost.proTeile(gemischt), [.wippe, .klangbrett])
        XCTAssertEqual(Bahnpost.ohneProTeile(gemischt), [rampe])
        XCTAssertTrue(Bahnpost.proTeile(Schaubild.postbahn).isEmpty)
    }

    // MARK: Karte

    func testKarteTraegtLesbarenCode() throws {
        for teile in try probe().heil.map(\.teile) {
            let karte = Grusskarte(teile: teile)
            let bild = karte.bild()
            XCTAssertEqual(bild.size, Grusskarte.mass)
            let adresse = try XCTUnwrap(karte.adresse).absoluteString
            let leser = try XCTUnwrap(CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                                                 options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
            let funde = leser.features(in: try XCTUnwrap(CIImage(image: bild))).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
            XCTAssertEqual(funde, [adresse], "\(teile.count) Teile")
        }
    }

    func testKarteOhneToeneUndOhneLink() {
        let stumm = Grusskarte(teile: [Setzling(teil: .rampe, x: 180, y: 70, dreh: 0)])
        XCTAssertEqual(stumm.bild().size, Grusskarte.mass)
        let ungueltig = Grusskarte(teile: [rampe, rampe])
        XCTAssertNil(ungueltig.adresse)
        XCTAssertEqual(ungueltig.bild().size, Grusskarte.mass)
    }

    // MARK: Regal und Übernahme

    func testWeiterbauenVerliertNichts() {
        let buch = Werkbuch(fluechtig: true)
        XCTAssertTrue(buch.weiterbauen(Schaubild.postbahn))
        XCTAssertTrue(buch.regal.isEmpty, "leeres Brett kommt nicht ins Regal")
        XCTAssertTrue(buch.weiterbauen([rampe]))
        XCTAssertEqual(buch.wiese, [rampe])
        XCTAssertEqual(buch.regal.map(\.teile), [Schaubild.postbahn])
        // Aus dem Regal zurückholen tauscht die beiden.
        XCTAssertTrue(buch.weiterbauen(Schaubild.postbahn, ausFach: buch.regal[0].id))
        XCTAssertEqual(buch.wiese, Schaubild.postbahn)
        XCTAssertEqual(buch.regal.map(\.teile), [[rampe]])
        // Dieselbe Bahn noch einmal: nichts doppelt.
        XCTAssertTrue(buch.weiterbauen(Schaubild.postbahn))
        XCTAssertEqual(buch.regal.count, 1)
    }

    /// „Ohne diese Teile weiterbauen“: Das geschickte Original landet im Regal, oder es passiert gar nichts.
    func testTeiluebernahmeBehaeltDasOriginal() {
        let buch = Werkbuch(fluechtig: true)
        XCTAssertTrue(buch.weiterbauen([rampe], original: Schaubild.postbahn))
        XCTAssertEqual(buch.wiese, [rampe])
        XCTAssertEqual(buch.regal.map(\.teile), [Schaubild.postbahn])
        let voll = Werkbuch(fluechtig: true)
        for i in 0..<Werkbuch.regalplaetze {
            XCTAssertTrue(voll.insRegal([Setzling(teil: .rampe, x: 180, y: 400, dreh: i % 24), Setzling(teil: .rampe, x: 100, y: Double(i), dreh: 0)],
                                        herkunft: .werkbank))
        }
        XCTAssertFalse(voll.weiterbauen([rampe], original: Schaubild.postbahn), "kein Platz fürs Original")
        XCTAssertTrue(voll.wiese.isEmpty)
        XCTAssertEqual(voll.regal.count, Werkbuch.regalplaetze)
    }

    func testVollesRegalWirftNichtsWeg() {
        let buch = Werkbuch(fluechtig: true)
        for i in 0..<Werkbuch.regalplaetze {
            XCTAssertTrue(buch.insRegal([Setzling(teil: .rampe, x: 180, y: 400, dreh: i % 24), Setzling(teil: .rampe, x: 100, y: Double(i), dreh: 0)],
                                        herkunft: .werkbank))
        }
        XCTAssertFalse(buch.insRegal([rampe], herkunft: .post))
        buch.merkeWiese([rampe])
        XCTAssertFalse(buch.weiterbauen(Schaubild.postbahn))
        XCTAssertEqual(buch.wiese, [rampe], "eigene Bahn bleibt stehen")
        XCTAssertEqual(buch.regal.count, Werkbuch.regalplaetze)
        buch.ausRegal(buch.regal[3].id)
        XCTAssertTrue(buch.weiterbauen(Schaubild.postbahn))
    }

    func testLinkOeffnetVorspielUndUebernahmeBautWieseNeu() throws {
        let halle = Hallendienst(stumm: true)
        halle.schrankOffen = true
        halle.linkGeoeffnet(try XCTUnwrap(URL(string: "https://example.com")))
        XCTAssertNil(halle.vorspiel)
        XCTAssertTrue(halle.schrankOffen, "fremde Adresse ändert nichts")
        halle.linkGeoeffnet(try XCTUnwrap(Bahnpost.adresse(Schaubild.postbahn)))
        XCTAssertEqual(halle.vorspiel?.inhalt, .bahn(Schaubild.postbahn))
        XCTAssertFalse(halle.schrankOffen)
        let vorher = halle.wiesenstand
        halle.zurWiese()
        XCTAssertNil(halle.vorspiel)
        XCTAssertEqual(halle.pfad, [.wiese])
        XCTAssertNotEqual(halle.wiesenstand, vorher)
    }

    // MARK: Alte Spielstände

    private func ablage(_ inhalt: String) throws -> URL {
        let ordner = FileManager.default.temporaryDirectory.appendingPathComponent("murmel-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: ordner) }
        let datei = ordner.appendingPathComponent("werkbuch.json")
        try Data(inhalt.utf8).write(to: datei)
        return datei
    }

    /// So schreibt Version 1.0 (ohne Regal).
    private let spielstand10 = """
    {"sterne":{"w1-01":3,"w1-02":1},"bauten":{"w1-03":[{"vorrat":0,"teil":{"teil":"rampe","x":180,"y":300,"dreh":23}}]},
     "wiese":[{"teil":"klangbrett","x":180,"y":400,"dreh":2,"ton":5}],"zuletzt":"w1-03","geloesteSeitStart":0}
    """

    func testSpielstandAusVersionEinsNullBleibt() throws {
        let datei = try ablage(spielstand10)
        let buch = Werkbuch(datei: datei)
        XCTAssertEqual(buch.sterne("w1-01"), 3)
        XCTAssertEqual(buch.sterne("w1-02"), 1)
        XCTAssertEqual(buch.bau("w1-03").first?.teil, Setzling(teil: .rampe, x: 180, y: 300, dreh: 23))
        XCTAssertEqual(buch.seite.zuletzt, "w1-03")
        let alt = [Setzling(teil: .klangbrett, x: 180, y: 400, dreh: 2, ton: 5)]
        XCTAssertEqual(buch.wiese, alt)
        XCTAssertTrue(buch.regal.isEmpty)
        XCTAssertNotNil(Bahnpost.adresse(alt), "Bahnen aus 1.0 lassen sich verschicken")

        XCTAssertTrue(buch.weiterbauen(Schaubild.postbahn))
        let neu = Werkbuch(datei: datei)
        XCTAssertEqual(neu.sterne("w1-01"), 3)
        XCTAssertEqual(neu.wiese, Schaubild.postbahn)
        XCTAssertEqual(neu.regal.map(\.teile), [alt], "Bahn aus 1.0 liegt im Regal")
    }

    func testKaputtesRegalKostetKeineSterne() throws {
        let datei = try ablage(spielstand10.replacingOccurrences(of: "\"geloesteSeitStart\":0", with: "\"regal\":[{\"teile\":7}]"))
        let buch = Werkbuch(datei: datei)
        XCTAssertEqual(buch.sterne("w1-01"), 3)
        XCTAssertTrue(buch.regal.isEmpty)
    }

    func testUnlesbarerSpielstandWirdBeiseitegelegt() throws {
        let datei = try ablage("{kein json")
        let buch = Werkbuch(datei: datei)
        buch.eintragen("w1-01", sterne: 1)
        XCTAssertEqual(try String(contentsOf: datei.appendingPathExtension("unlesbar"), encoding: .utf8), "{kein json")
    }
}
