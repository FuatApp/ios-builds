import Foundation
import MurmelCore
import SwiftUI
import UIKit

/// Eine Runde am Werktisch: Bauen (setzen, schieben, drehen, rückgängig) und Laufen lassen.
/// Dient Level und Freiem Bauen (dort mit unbegrenztem Vorrat).
@MainActor
final class Tischrunde: ObservableObject {
    enum Gang: Equatable {
        case bauen
        case rollen
        case fertig(Urteil)
    }

    let plan: Bahnplan
    /// Freies Bauen: diese Teile beliebig oft, sonst nil (Vorrat des Levels).
    let wiesenTeile: [Bauteil]?

    @Published private(set) var stuecke: [Werkstueck] = []
    @Published private(set) var gang: Gang = .bauen
    @Published var auswahl: Int?
    @Published var vorratWahl: Int?
    @Published private(set) var geist: Setzling?
    @Published private(set) var geistGueltig = true
    @Published private(set) var vorschau: [(Double, Double)] = []
    @Published private(set) var tipp: Setzling?
    @Published private(set) var tippGenutzt = false
    @Published private(set) var bild = 0

    private var verlauf: [[Werkstueck]] = []
    private(set) var werk: Rollwerk?
    private var gesehen = 0
    private var glut: [Int: Double] = [:]
    private var noten: [(x: Double, y: Double, alter: Double, ton: Int)] = []
    private var letzterTakt: Date?
    private var laufUhr = 0.0
    private var eingefroren = false
    var orgel: Klangorgel?
    var regler: Werkstattregler?
    private let klopfer = UIImpactFeedbackGenerator(style: .light)
    /// Gespielte Töne des letzten Laufs (Melodie noch mal hören, Video-Export).
    private(set) var letzteToene: [(Int, Klangart)] = []

    init(plan: Bahnplan, wiesenTeile: [Bauteil]? = nil, gemerkt: [Werkstueck] = []) {
        self.plan = plan
        self.wiesenTeile = wiesenTeile
        stuecke = gemerkt.filter { st in
            wiesenTeile != nil || (st.vorrat >= 0 && st.vorrat < plan.vorrat.count)
        }
        neueVorschau()
    }

    var gesetzt: [Setzling] { stuecke.map(\.teil) }

    // MARK: Vorrat

    /// Vorratsplätze: im Level die Teile des Levels, im Freien Bauen je Art ein Platz.
    var vorratsArten: [(teil: Bauteil, ton: Int?)] {
        if let wiesenTeile { return wiesenTeile.map { (teil: $0, ton: $0 == .klangbrett ? 0 : nil) } }
        return plan.vorrat.map { (teil: $0.teil, ton: $0.ton) }
    }

    func belegt(_ platz: Int) -> Bool {
        wiesenTeile == nil && stuecke.contains { $0.vorrat == platz }
    }

    private func neuesTeil(platz: Int, x: Double, y: Double, dreh: Int) -> Setzling {
        let art = vorratsArten[platz]
        var ton = art.ton
        if wiesenTeile != nil && art.teil == .klangbrett {
            ton = stuecke.filter { $0.teil.teil == .klangbrett }.count % 8
        }
        return Setzling(teil: art.teil, x: Bauplatz.einrasten(x), y: Bauplatz.einrasten(y), dreh: dreh, ton: ton)
    }

    // MARK: Bauen

    private func merken() {
        verlauf.append(stuecke)
        if verlauf.count > 60 { verlauf.removeFirst() }
    }

    func darfSetzen(_ teil: Setzling, ohne index: Int? = nil) -> Bool {
        var andere = gesetzt
        if let index, index < andere.count { andere.remove(at: index) }
        return Bauplatz.erlaubt(teil, in: plan, neben: andere)
    }

    /// Ziehen aus dem Vorrat oder Tippen mit gewähltem Vorratsplatz.
    func zeigeGeist(platz: Int, bei punkt: (Double, Double)?) {
        guard gang == .bauen, let punkt, platz < vorratsArten.count, !belegt(platz) else {
            geist = nil
            return
        }
        let teil = neuesTeil(platz: platz, x: punkt.0, y: punkt.1, dreh: 0)
        geist = teil
        geistGueltig = darfSetzen(teil)
    }

    @discardableResult
    func setze(platz: Int, bei punkt: (Double, Double)) -> Bool {
        geist = nil
        guard gang == .bauen, platz < vorratsArten.count, !belegt(platz) else { return false }
        let teil = neuesTeil(platz: platz, x: punkt.0, y: punkt.1, dreh: 0)
        guard darfSetzen(teil) else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            return false
        }
        merken()
        stuecke.append(Werkstueck(vorrat: platz, teil: teil))
        auswahl = stuecke.count - 1
        if wiesenTeile == nil { vorratWahl = nil }
        tipp = nil
        geaendert()
        return true
    }

    /// Verschieben eines gesetzten Teils (Vorschau während des Ziehens).
    func schiebeGeist(_ index: Int, nach punkt: (Double, Double)) {
        guard index < stuecke.count else { return }
        var teil = stuecke[index].teil
        teil.x = Bauplatz.einrasten(punkt.0)
        teil.y = Bauplatz.einrasten(punkt.1)
        geist = teil
        geistGueltig = darfSetzen(teil, ohne: index)
    }

    func schiebe(_ index: Int, nach punkt: (Double, Double)) {
        geist = nil
        guard gang == .bauen, index < stuecke.count else { return }
        var teil = stuecke[index].teil
        teil.x = Bauplatz.einrasten(punkt.0)
        teil.y = Bauplatz.einrasten(punkt.1)
        guard teil != stuecke[index].teil, darfSetzen(teil, ohne: index) else { return }
        merken()
        stuecke[index].teil = teil
        geaendert()
    }

    /// Drehen in 15°-Schritten; bei belegtem Platz bleibt das Teil, wo es ist.
    func drehe(_ schritte: Int) {
        guard gang == .bauen, let a = auswahl, a < stuecke.count, schritte != 0 else { return }
        var teil = stuecke[a].teil
        teil.dreh = ((teil.dreh + schritte) % 24 + 24) % 24
        guard darfSetzen(teil, ohne: a) else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            return
        }
        merken()
        stuecke[a].teil = teil
        geaendert()
    }

    func zurueckInDenVorrat() {
        guard gang == .bauen, let a = auswahl, a < stuecke.count else { return }
        merken()
        stuecke.remove(at: a)
        auswahl = nil
        geaendert()
    }

    func rueckgaengig() {
        guard gang == .bauen, let vorher = verlauf.popLast() else { return }
        stuecke = vorher
        auswahl = nil
        geaendert()
    }

    var kannRueckgaengig: Bool { !verlauf.isEmpty }

    func abraeumen() {
        guard gang == .bauen, !stuecke.isEmpty else { return }
        merken()
        stuecke.removeAll()
        auswahl = nil
        geaendert()
    }

    /// Welches gesetzte Teil liegt unter dem Finger (18 Einheiten Fangradius)?
    func teil(bei punkt: (Double, Double)) -> Int? {
        var bestes: (Int, Double)?
        for (i, st) in stuecke.enumerated() {
            for k in Teilform.umriss(st.teil) {
                let abstand = Bauplatz.streckenAbstand2((punkt.0, punkt.1, punkt.0, punkt.1), k)
                if abstand < 18 * 18, bestes == nil || abstand < bestes!.1 { bestes = (i, abstand) }
            }
        }
        return bestes?.0
    }

    func zeigeTipp(_ teil: Setzling?) {
        tipp = teil
        if teil != nil { tippGenutzt = true }
    }

    /// Nächster Teil der Referenzlösung, den der Spieler noch nicht genau so gesetzt hat.
    var naechsterTipp: Setzling? {
        plan.referenz.first { ref in !gesetzt.contains { $0.teil == ref.teil && $0.x == ref.x && $0.y == ref.y && $0.dreh == ref.dreh } }
    }

    private func geaendert() {
        neueVorschau()
        bild += 1
    }

    private func neueVorschau() {
        vorschau = Flugvorschau.bahn(plan, gesetzt)
    }

    /// Screenshots/Schaukasten: Referenzlösung (ganz oder bis auf das letzte Teil) setzen.
    func uebernehmeReferenz(alle: Bool) {
        var neu: [Werkstueck] = []
        for (i, teil) in plan.referenz.enumerated() {
            neu.append(Werkstueck(vorrat: plan.loesung[i].vorrat, teil: teil))
        }
        if !alle, neu.count > 1 { neu.removeLast() }
        stuecke = neu
        auswahl = alle ? nil : neu.count - 1
        geaendert()
    }

    /// Screenshot „Freies Bauen“: eine fertige Vorführmaschine setzen.
    func vorfuehren(_ teile: [Setzling]) {
        stuecke = teile.map { Werkstueck(vorrat: Bauteil.allCases.firstIndex(of: $0.teil) ?? 0, teil: $0) }
        auswahl = nil
        geaendert()
    }

    /// Lauf anhalten, ohne ihn zu beenden (Standbild für Screenshots).
    func einfrieren() { eingefroren = true }

    // MARK: Laufen

    func los() {
        guard gang == .bauen else { return }
        auswahl = nil
        tipp = nil
        geist = nil
        werk = Rollwerk(plan: plan, gesetzt: gesetzt)
        gesehen = 0
        glut = [:]
        noten = []
        letzteToene = []
        letzterTakt = nil
        laufUhr = 0
        orgel?.an = regler?.ton ?? true
        orgel?.wecken()
        gang = .rollen
        bild += 1
    }

    func anhalten() {
        werk = nil
        orgel?.rollen(0)
        gang = .bauen
        bild += 1
    }

    func weiterBauen() {
        if case .fertig = gang { anhalten() }
    }

    /// Ein Bildtakt: Physik in Echtzeit nachziehen (höchstens 12 Schritte je Bild).
    func takt(_ jetzt: Date) {
        guard gang == .rollen, let werk else { return }
        if eingefroren { return }
        let vergangen = letzterTakt.map { min(0.05, jetzt.timeIntervalSince($0)) } ?? (1.0 / 60.0)
        letzterTakt = jetzt
        var schritte = Int((vergangen / Rollwerk.dt).rounded())
        schritte = max(1, min(12, schritte))
        werk.schritte(schritte)
        laufUhr += Double(schritte) * Rollwerk.dt
        verarbeiteKlaenge(werk)
        altern(Double(schritte) * Rollwerk.dt)
        let rollend = werk.kugeln.filter(\.lebt)
        let tempo = rollend.map { ($0.vx * $0.vx + $0.vy * $0.vy).squareRoot() }.reduce(0, +)
        orgel?.rollen(rollend.isEmpty ? 0 : min(1, tempo / Double(rollend.count) / 600))
        if werk.fertig {
            orgel?.rollen(0)
            gang = .fertig(Urteil.faellen(werk))
        }
        bild += 1
    }

    /// Für Screenshots: Lauf bis zu einer Zeit vorspulen, Glocken leuchten frisch.
    func vorspulen(sekunden: Double) {
        guard let werk else { return }
        let ziel = Int(sekunden / Rollwerk.dt)
        while werk.schritt < ziel && !werk.fertig {
            werk.schrittVor()
        }
        laufUhr = werk.zeit
        verarbeiteKlaenge(werk, still: true)
        bild += 1
    }

    private func verarbeiteKlaenge(_ werk: Rollwerk, still: Bool = false) {
        let neu = werk.klaenge.dropFirst(gesehen)
        gesehen = werk.klaenge.count
        for k in neu {
            let alter = max(0, laufUhr - Double(k.schritt) * Rollwerk.dt)
            if k.quelle >= 1000 {
                let gi = k.quelle - 1000
                glut[gi] = alter
                let g = plan.glocken[gi]
                noten.append((x: g.x, y: g.y, alter: alter, ton: k.ton))
                letzteToene.append((k.ton, .glocke))
                if !still { orgel?.schlage(stufe: k.ton, art: .glocke) }
            } else {
                let teile = plan.fest + gesetzt
                if k.quelle < teile.count {
                    let p = teile[k.quelle]
                    noten.append((x: p.x, y: p.y, alter: alter, ton: k.ton))
                }
                letzteToene.append((k.ton, .holzplatte))
                if !still { orgel?.schlage(stufe: k.ton, art: .holzplatte) }
            }
            if !still, regler?.haptik ?? true { klopfer.impactOccurred(intensity: 0.6) }
        }
    }

    private func altern(_ dt: Double) {
        for key in glut.keys { glut[key] = (glut[key] ?? 0) + dt }
        noten = noten.map { (x: $0.x, y: $0.y, alter: $0.alter + dt, ton: $0.ton) }.filter { $0.alter < 1.3 }
    }

    // MARK: Zeichnen

    func szene(raster: Bool) -> Brettszene {
        var s = Brettszene(plan: plan)
        s.gesetzt = gesetzt
        s.raster = raster && gang == .bauen
        s.uhr = laufUhr
        if let werk, gang != .bauen {
            s.kanten = werk.kanten
            s.kugeln = werk.kugeln.filter { $0.lage != .draussen }.map { (x: $0.x, y: $0.y, farbe: $0.farbe) }
            s.glut = glut
            s.noten = noten
        } else {
            s.vorschau = vorschau
            s.auswahl = auswahl
            s.geist = geist
            s.geistGueltig = geistGueltig
            s.tipp = tipp
            s.kugeln = [(x: plan.start.x, y: plan.start.y, farbe: plan.start.murmeln.first ?? 0)]
        }
        return s
    }
}
