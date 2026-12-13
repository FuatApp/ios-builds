import XCTest
@testable import Murmelwerk

/// Attrappe für das Werbe-SDK: zählt mit, antwortet sofort.
@MainActor
private final class Attrappenplakat: Plakatierer {
    var startErgebnis = true
    var pauseBereit = true
    var tippGeladen = true
    var tippVerdient = true
    private(set) var starts: [(schluessel: String, persoenlich: Bool)] = []
    private(set) var gemeldeteEinwilligungen: [Bool] = []
    private(set) var pausen = 0
    private(set) var tipps = 0
    private(set) var bestellungen = 0
    /// Startet das SDK erst, wenn der Test es sagt.
    var zoegerlich = false
    private(set) var fertigMelden: (@MainActor (Bool) -> Void)?

    func anwerfen(schluessel: String, persoenlich: Bool, fertig: @escaping @MainActor (Bool) -> Void) {
        starts.append((schluessel, persoenlich))
        if zoegerlich { fertigMelden = fertig } else { fertig(startErgebnis) }
    }

    func einwilligen(persoenlich: Bool) { gemeldeteEinwilligungen.append(persoenlich) }

    func vorladen(pause: String?, tipp: String?, bescheid: @escaping @MainActor () -> Void) {
        bestellungen += 1
        bescheid()
    }

    func pauseZeigen(danach: @escaping @MainActor () -> Void) -> Bool {
        pausen += 1
        danach()
        return true
    }

    func tippZeigen(ergebnis: @escaping @MainActor (Bool) -> Void) -> Bool {
        tipps += 1
        ergebnis(tippVerdient)
        return true
    }
}

/// Attrappe für die iOS-Tracking-Abfrage.
@MainActor
private final class Attrappenspur: Spurfrage {
    var stand: Spurfreigabe
    var antwortBeimFragen: Spurfreigabe
    private(set) var gefragt = 0

    init(stand: Spurfreigabe = .offen, antwort: Spurfreigabe = .abgelehnt) {
        self.stand = stand
        antwortBeimFragen = antwort
    }

    func lesen() -> Spurfreigabe { stand }

    func erbitten() async -> Spurfreigabe {
        gefragt += 1
        stand = antwortBeimFragen
        return stand
    }
}

private final class Stellbareuhr {
    var jetzt = Date(timeIntervalSince1970: 1_800_000_000)
    func vor(_ sekunden: TimeInterval) { jetzt = jetzt.addingTimeInterval(sekunden) }
}

@MainActor
final class LitfassTests: XCTestCase {
    private let konzession = Litfasskonzession(appSchluessel: "probeSchluessel", streifenEinheit: "s1",
                                               pausenEinheit: "p1", tippEinheit: "t1")

    /// Eigener, leerer Speicher je Test (eindeutiger Suite-Name).
    private func frischeAblage() -> UserDefaults {
        let name = "murmelwerk.litfasstests." + UUID().uuidString
        let ablage = UserDefaults(suiteName: name) ?? .standard
        ablage.removePersistentDomain(forName: name)
        return ablage
    }

    private func bauen(plakat: Attrappenplakat?, spur: Attrappenspur, ablage: UserDefaults,
                       uhr: Stellbareuhr = Stellbareuhr(), stumm: Bool = false,
                       mitKonzession: Bool = true) -> Litfass {
        Litfass(konzession: mitKonzession ? konzession : nil,
                schalter: Litfassschalter(stumm: stumm),
                plakat: plakat, spur: spur, merkzettel: ablage, uhr: { uhr.jetzt })
    }

    /// Gratisversion, Karte bestätigt, SDK läuft.
    private func laufend(_ plakat: Attrappenplakat, ablage: UserDefaults, uhr: Stellbareuhr) async -> Litfass {
        let litfass = bauen(plakat: plakat, spur: Attrappenspur(), ablage: ablage, uhr: uhr)
        litfass.kaufstand(pro: false)
        await litfass.hinweisBestaetigt()
        return litfass
    }

    // MARK: Pausentakt (reiner Wert)

    func testTaktVerlangtDreiGeloesteLevel() {
        var takt = Pausentakt()
        let jetzt = Date()
        takt.levelGezaehlt()
        takt.levelGezaehlt()
        XCTAssertFalse(takt.faellig(um: jetzt))
        takt.levelGezaehlt()
        XCTAssertTrue(takt.faellig(um: jetzt))
    }

    func testTaktVerlangtDreiMinutenRuhe() {
        var takt = Pausentakt()
        let start = Date(timeIntervalSince1970: 0)
        takt.pauseGelaufen(um: start)
        for _ in 0..<5 { takt.levelGezaehlt() }
        XCTAssertFalse(takt.faellig(um: start.addingTimeInterval(179)))
        XCTAssertTrue(takt.faellig(um: start.addingTimeInterval(180)))
    }

    func testTaktUeberstehtNeustart() {
        let ablage = frischeAblage()
        var takt = Pausentakt()
        takt.levelGezaehlt()
        takt.pauseGelaufen(um: Date(timeIntervalSince1970: 42))
        takt.levelGezaehlt()
        takt.sichern(ablage)
        XCTAssertEqual(Pausentakt.laden(ablage), takt)
    }

    // MARK: Pausen im Spiel

    func testPauseNurBeiJedemDrittenLevelUndNachRuhe() async {
        let ablage = frischeAblage()
        let plakat = Attrappenplakat()
        let uhr = Stellbareuhr()
        let litfass = await laufend(plakat, ablage: ablage, uhr: uhr)

        litfass.levelGeloest()
        litfass.levelGeloest()
        XCTAssertEqual(plakat.pausen, 0)
        litfass.levelGeloest()
        XCTAssertEqual(plakat.pausen, 1, "3. gelöstes Level")
        XCTAssertFalse(litfass.laeuftGerade)

        // Drei weitere Level innerhalb von 3 Minuten: keine Pause.
        uhr.vor(60)
        litfass.levelGeloest()
        litfass.levelGeloest()
        litfass.levelGeloest()
        XCTAssertEqual(plakat.pausen, 1)

        // Nach Ablauf der Ruhezeit reicht das nächste gelöste Level.
        uhr.vor(121)
        litfass.levelGeloest()
        XCTAssertEqual(plakat.pausen, 2)
    }

    func testZaehlerPersistentUeberNeuenLitfass() async {
        let ablage = frischeAblage()
        let plakat = Attrappenplakat()
        let uhr = Stellbareuhr()
        let erster = await laufend(plakat, ablage: ablage, uhr: uhr)
        erster.levelGeloest()
        erster.levelGeloest()

        let zweitesPlakat = Attrappenplakat()
        let zweiter = await laufend(zweitesPlakat, ablage: ablage, uhr: uhr)
        zweiter.levelGeloest()
        XCTAssertEqual(zweitesPlakat.pausen, 1, "Zählerstand 2 aus dem Speicher plus 1")
    }

    // MARK: Pro

    func testProBekommtNieWerbung() async {
        let ablage = frischeAblage()
        let plakat = Attrappenplakat()
        let spur = Attrappenspur()
        let litfass = bauen(plakat: plakat, spur: spur, ablage: ablage)
        litfass.kaufstand(pro: true)
        XCTAssertFalse(litfass.brauchtHinweis)
        await litfass.hinweisBestaetigt()
        for _ in 0..<9 { litfass.levelGeloest() }
        XCTAssertTrue(plakat.starts.isEmpty, "SDK startet für Pro nie")
        XCTAssertEqual(spur.gefragt, 0, "Pro wird nie nach Tracking gefragt")
        XCTAssertEqual(plakat.pausen, 0)
        XCTAssertFalse(litfass.streifenSichtbar)
        XCTAssertFalse(litfass.schrankSichtbar)
        XCTAssertFalse(litfass.tippBereit)
    }

    func testKaufMittenImSpielStopptWerbung() async {
        let ablage = frischeAblage()
        let plakat = Attrappenplakat()
        let litfass = await laufend(plakat, ablage: ablage, uhr: Stellbareuhr())
        XCTAssertTrue(litfass.streifenSichtbar)
        XCTAssertTrue(litfass.tippBereit)
        litfass.kaufstand(pro: true)
        XCTAssertFalse(litfass.streifenSichtbar)
        XCTAssertFalse(litfass.tippBereit)
        for _ in 0..<6 { litfass.levelGeloest() }
        XCTAssertEqual(plakat.pausen, 0)
        var antwort: Bool?
        litfass.tippAnsehen { antwort = $0 }
        XCTAssertEqual(antwort, false)
        XCTAssertEqual(plakat.tipps, 0)
    }

    /// 1.1: Kauf, während das SDK noch hochfährt. Danach darf keine Anzeige mehr geladen werden.
    func testKaufWaehrendDesSdkStartsLaedtNichts() async {
        let plakat = Attrappenplakat()
        plakat.zoegerlich = true
        let litfass = bauen(plakat: plakat, spur: Attrappenspur(), ablage: frischeAblage())
        litfass.kaufstand(pro: false)
        await litfass.hinweisBestaetigt()
        XCTAssertEqual(plakat.starts.count, 1)
        litfass.kaufstand(pro: true)
        plakat.fertigMelden?(true)
        XCTAssertEqual(plakat.bestellungen, 0, "für Pro wird nichts vorgeladen")
        XCTAssertFalse(litfass.streifenSichtbar)
        // Erstattung in derselben Sitzung: erst jetzt wird bestellt, und nur einmal.
        litfass.kaufstand(pro: false)
        litfass.kaufstand(pro: false)
        XCTAssertEqual(plakat.bestellungen, 1)
    }

    /// Ohne geklärten Kaufstand startet nichts, auch wenn der Hinweis schon früher bestätigt wurde.
    func testVorDerKaufpruefungStartetNichts() async {
        let ablage = frischeAblage()
        ablage.set(true, forKey: Litfass.gelesenSchluessel)
        let plakat = Attrappenplakat()
        let litfass = bauen(plakat: plakat, spur: Attrappenspur(stand: .erlaubt), ablage: ablage)
        litfass.neuGelesen()
        litfass.levelGeloest()
        XCTAssertTrue(plakat.starts.isEmpty)
        XCTAssertFalse(litfass.streifenSichtbar || litfass.streifenUnterwegs)
        litfass.kaufstand(pro: false)
        XCTAssertEqual(plakat.starts.count, 1)
    }

    // MARK: ATT-Ablauf

    func testPersonalisiertNurBeiErlaubnis() async {
        let ablage = frischeAblage()
        let plakat = Attrappenplakat()
        let spur = Attrappenspur(stand: .offen, antwort: .erlaubt)
        let litfass = bauen(plakat: plakat, spur: spur, ablage: ablage)
        litfass.kaufstand(pro: false)
        XCTAssertTrue(plakat.starts.isEmpty, "vor der Karte startet nichts")
        await litfass.hinweisBestaetigt()
        XCTAssertEqual(spur.gefragt, 1)
        XCTAssertEqual(plakat.starts.count, 1)
        XCTAssertEqual(plakat.starts.first?.persoenlich, true)
        XCTAssertEqual(plakat.starts.first?.schluessel, "probeSchluessel")
    }

    func testAbgelehntHeisstNichtPersonalisiert() async {
        for antwort in [Spurfreigabe.abgelehnt, .eingeschraenkt] {
            let ablage = frischeAblage()
            let plakat = Attrappenplakat()
            let spur = Attrappenspur(stand: .offen, antwort: antwort)
            let litfass = bauen(plakat: plakat, spur: spur, ablage: ablage)
            litfass.kaufstand(pro: false)
            await litfass.hinweisBestaetigt()
            XCTAssertEqual(plakat.starts.first?.persoenlich, false, "\(antwort)")
        }
    }

    func testSystemFrageNurWennNochOffen() async {
        let ablage = frischeAblage()
        let plakat = Attrappenplakat()
        let spur = Attrappenspur(stand: .abgelehnt, antwort: .erlaubt)
        let litfass = bauen(plakat: plakat, spur: spur, ablage: ablage)
        litfass.kaufstand(pro: false)
        await litfass.hinweisBestaetigt()
        XCTAssertEqual(spur.gefragt, 0)
        XCTAssertEqual(plakat.starts.first?.persoenlich, false)
    }

    func testNeuGelesenMeldetGeaenderteErlaubnis() async {
        let ablage = frischeAblage()
        let plakat = Attrappenplakat()
        let spur = Attrappenspur(stand: .offen, antwort: .abgelehnt)
        let litfass = bauen(plakat: plakat, spur: spur, ablage: ablage)
        litfass.kaufstand(pro: false)
        await litfass.hinweisBestaetigt()
        spur.stand = .erlaubt
        litfass.neuGelesen()
        XCTAssertEqual(litfass.freigabe, .erlaubt)
        XCTAssertEqual(plakat.gemeldeteEinwilligungen.last, true)
    }

    // MARK: Hinweis-Karte

    func testHinweisNurInDerGratisversion() {
        let ablage = frischeAblage()
        let gratis = bauen(plakat: Attrappenplakat(), spur: Attrappenspur(), ablage: ablage)
        XCTAssertFalse(gratis.brauchtHinweis, "vor der StoreKit-Prüfung nie")
        gratis.kaufstand(pro: false)
        XCTAssertTrue(gratis.brauchtHinweis)

        let pro = bauen(plakat: Attrappenplakat(), spur: Attrappenspur(), ablage: ablage)
        pro.kaufstand(pro: true)
        XCTAssertFalse(pro.brauchtHinweis)
    }

    func testHinweisNichtInProbeOhneSdkOderOhneKonzession() {
        let ablage = frischeAblage()
        let probe = bauen(plakat: Attrappenplakat(), spur: Attrappenspur(), ablage: ablage, stumm: true)
        probe.kaufstand(pro: false)
        XCTAssertFalse(probe.brauchtHinweis)

        let ohneSdk = bauen(plakat: nil, spur: Attrappenspur(), ablage: ablage)
        ohneSdk.kaufstand(pro: false)
        XCTAssertFalse(ohneSdk.brauchtHinweis)

        let ohneKonzession = bauen(plakat: Attrappenplakat(), spur: Attrappenspur(), ablage: ablage, mitKonzession: false)
        ohneKonzession.kaufstand(pro: false)
        XCTAssertFalse(ohneKonzession.brauchtHinweis)
    }

    func testHinweisBleibtBestaetigt() async {
        let ablage = frischeAblage()
        let erster = bauen(plakat: Attrappenplakat(), spur: Attrappenspur(), ablage: ablage)
        erster.kaufstand(pro: false)
        await erster.hinweisBestaetigt()
        XCTAssertFalse(erster.brauchtHinweis)

        let zweiter = bauen(plakat: Attrappenplakat(), spur: Attrappenspur(), ablage: ablage)
        zweiter.kaufstand(pro: false)
        XCTAssertFalse(zweiter.brauchtHinweis)
    }

    // MARK: Tipp-Video

    func testTippMeldetNurVerdienteBelohnung() async {
        let ablage = frischeAblage()
        let plakat = Attrappenplakat()
        let litfass = await laufend(plakat, ablage: ablage, uhr: Stellbareuhr())
        var ergebnisse: [Bool] = []
        litfass.tippAnsehen { ergebnisse.append($0) }
        plakat.tippVerdient = false
        litfass.tippAnsehen { ergebnisse.append($0) }
        XCTAssertEqual(ergebnisse, [true, false])
        XCTAssertFalse(litfass.laeuftGerade)
    }

    // MARK: Info.plist und Startargumente

    func testKonzessionAusInfoPlist() {
        let voll: [String: Any] = ["MurmelReklame": "levelplay", "MurmelReklameSchluessel": "abc123",
                                   "MurmelReklameStreifen": "s", "MurmelReklamePause": "p", "MurmelReklameTipp": "t"]
        XCTAssertEqual(Litfasskonzession.lesen(aus: voll)?.appSchluessel, "abc123")
        XCTAssertEqual(Litfasskonzession.lesen(aus: voll)?.tippEinheit, "t")

        var aus = voll
        aus["MurmelReklame"] = "off"
        XCTAssertNil(Litfasskonzession.lesen(aus: aus))

        var offeneVariable = voll
        offeneVariable["MurmelReklameSchluessel"] = "$(MURMEL_KEY)"
        XCTAssertNil(Litfasskonzession.lesen(aus: offeneVariable))
    }

    func testProbeUndSchaubildSchaltenStumm() {
        XCTAssertTrue(Litfassschalter.aus(argumente: ["-murmelProbe"], umgebung: [:]).stumm)
        XCTAssertTrue(Litfassschalter.aus(argumente: ["-murmelSchaubild"], umgebung: [:]).stumm)
        XCTAssertFalse(Litfassschalter.aus(argumente: ["-irgendwas"], umgebung: [:]).stumm)
    }
}
