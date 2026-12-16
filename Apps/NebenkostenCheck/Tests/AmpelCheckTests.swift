import Foundation
import Testing
@testable import NebenkostenCheck

/// Unit-Tests für die Ampel (CONTENT.md 2.4: Schwellen 125 %/200 %, Bagatellgrenze,
/// alle Overrides). Werte-Beispiele direkt aus dem Content-Dokument.
struct AmpelCheckTests {

    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func position(_ kategorieID: String, _ betrag: Decimal,
                          bezeichnung: String = "Test") -> AmpelCheck.PositionInput {
        .init(id: UUID(), kategorieID: kategorieID,
              bezeichnung: bezeichnung, mieteranteil: betrag)
    }

    /// Standard-Kontext: 70 m², 12 Monate, Abrechnungsjahr 2024.
    private func pruefe(_ positionen: [AmpelCheck.PositionInput],
                        flaeche: Double = 70,
                        endeJahr: Int = 2024) -> AmpelCheck.Gesamtergebnis {
        AmpelCheck.pruefe(positionen: positionen,
                          wohnflaeche: flaeche,
                          monate: 12,
                          zeitraumEnde: date(endeJahr, 12, 31),
                          calendar: calendar)
    }

    // MARK: Standard-Schwellen (Grün ≤ 125 %, Gelb ≤ 200 %, Rot > 200 %)

    @Test func genauAmReferenzwertIstGruen() {
        // Versicherung Ø 0,31 → 70 m² × 12 M × 0,31 = 260,40 €.
        let ergebnis = pruefe([position("versicherung", Decimal(string: "260.40")!)])
        #expect(ergebnis.einzel.first?.stufe == .gruen)
    }

    @Test func knappUnter125ProzentIstGruen() {
        // Versicherung: 125 % von 0,31 = 0,3875 →  ×70×12 = 325,50 €.
        let ergebnis = pruefe([position("versicherung", Decimal(string: "325.50")!)])
        #expect(ergebnis.einzel.first?.stufe == .gruen)
    }

    @Test func zwischen125Und200ProzentIstGelb() {
        // Versicherung 150 %: 0,465 ×70×12 = 390,60 €.
        let ergebnis = pruefe([position("versicherung", Decimal(string: "390.60")!)])
        #expect(ergebnis.einzel.first?.stufe == .gelb)
    }

    @Test func ueber200ProzentIstRot() {
        // Versicherung 250 %: 0,775 ×70×12 = 651 €.
        let ergebnis = pruefe([position("versicherung", Decimal(651))])
        #expect(ergebnis.einzel.first?.stufe == .rot)
    }

    // MARK: Bagatellgrenze (Override 5) — Beispiel aus CONTENT.md

    @Test func schornsteinfegerBagatellBleibtGruen() {
        // 0,09 statt Ø 0,04 = +125 %, aber Abweichung 0,05 → Grün (Beispiel 2.4).
        // 0,09 ×70×12 = 75,60 €.
        let ergebnis = pruefe([position("schornsteinfeger", Decimal(string: "75.60")!)])
        #expect(ergebnis.einzel.first?.stufe == .gruen)
    }

    @Test func bagatellPur() {
        #expect(AmpelCheck.stufe(wert: Decimal(string: "0.09")!,
                                 referenz: Decimal(string: "0.04")!) == .gruen)
        // Knapp über der Bagatellgrenze UND über 200 % → Rot.
        #expect(AmpelCheck.stufe(wert: Decimal(string: "0.10")!,
                                 referenz: Decimal(string: "0.04")!) == .rot)
    }

    // MARK: Heizungs-Fallback (Override 1: Grün ≤ 1,65 / Gelb ≤ 2,18 / Rot > 2,18)

    @Test func heizungImRahmenIstGruen() {
        // 1,30 €/m²/Monat: ×70×12 = 1092 €.
        let ergebnis = pruefe([position("heizung", Decimal(1092))])
        #expect(ergebnis.einzel.first?.stufe == .gruen)
        #expect(ergebnis.einzel.first?.hinweisKeys.contains("ampel.hinweis.heizungVerbrauch") == true)
    }

    @Test func heizungErhoehtIstGelb() {
        // 2,00 €/m²/Monat: ×70×12 = 1680 €.
        let ergebnis = pruefe([position("heizung", Decimal(1680))])
        #expect(ergebnis.einzel.first?.stufe == .gelb)
    }

    @Test func heizungDeutlichErhoehtIstRot() {
        // 2,50 €/m²/Monat: ×70×12 = 2100 €.
        let ergebnis = pruefe([position("heizung", Decimal(2100))])
        #expect(ergebnis.einzel.first?.stufe == .rot)
    }

    // MARK: Kabel-TV-Stichtag (Override 2)

    @Test func kabelNach30Juni2024IstImmerRot() {
        // Kleiner Betrag, wäre nach Referenz grün — Stichtags-Override greift.
        let ergebnis = pruefe([position("antenneKabel", Decimal(50))], endeJahr: 2024)
        #expect(ergebnis.einzel.first?.stufe == .rot)
        #expect(ergebnis.einzel.first?.hinweisKeys.contains("ampel.hinweis.kabelTV") == true)
    }

    @Test func kabelZeitraumBisJuni2024BleibtNormal() {
        // Zeitraum endet 30.06.2024 → kein Override; 0,07 ×70×6M... hier 12M-Kontext
        // vereinfachend: Ende 30.06.2024, 6 Monate.
        let ergebnis = AmpelCheck.pruefe(
            positionen: [position("antenneKabel", Decimal(string: "29.40")!)],
            wohnflaeche: 70, monate: 6,
            zeitraumEnde: date(2024, 6, 30), calendar: calendar)
        #expect(ergebnis.einzel.first?.stufe == .gruen)
        #expect(ergebnis.einzel.first?.hinweisKeys.isEmpty == true)
    }

    // MARK: Hauswart-Doppel (Override 3)

    @Test func hauswartMitSeparaterReinigungNutztNiedrigereReferenz() {
        // Hauswart 0,30 €/m²/Monat = 252 €: ohne Doppel grün (Ø 0,37),
        // mit separater Reinigung Referenz 0,21 → 0,30 > 0,2625 (125 %) → Gelb.
        let mitReinigung = pruefe([
            position("hauswart", Decimal(252)),
            position("gebaeudereinigung", Decimal(170))
        ])
        let hauswart = mitReinigung.einzel.first { $0.kategorieID == "hauswart" }
        #expect(hauswart?.stufe == .gelb)
        #expect(hauswart?.referenzwert == AmpelCheck.hauswartReferenzSeparat)
        #expect(hauswart?.hinweisKeys.contains("ampel.hinweis.hauswartDoppel") == true)

        let ohneReinigung = pruefe([position("hauswart", Decimal(252))])
        #expect(ohneReinigung.einzel.first?.stufe == .gruen)
    }

    // MARK: Grundsteuer-Reform (Override 6)

    @Test func grundsteuerAb2025WirdAufGelbGedeckelt() {
        // 0,60 €/m²/Monat = 504 € — nach Referenz 0,18 wäre das Rot (333 %).
        let ergebnis = pruefe([position("grundsteuer", Decimal(504))], endeJahr: 2025)
        #expect(ergebnis.einzel.first?.stufe == .gelb)
        #expect(ergebnis.einzel.first?.hinweisKeys.contains("ampel.hinweis.grundsteuerReform") == true)
    }

    @Test func grundsteuer2024BleibtUngedeckelt() {
        let ergebnis = pruefe([position("grundsteuer", Decimal(504))], endeJahr: 2024)
        #expect(ergebnis.einzel.first?.stufe == .rot)
    }

    // MARK: Gesamt-Check (Override 4)

    @Test func gesamtUeberObergrenzeIstMindestensGelb() {
        // Zwei einzeln grüne Positionen, Summe > 3,68 €/m²/Monat:
        // Heizung 1385 € (1,65) + Versicherung 260 € grün + „sonstige"-frei…
        // Einfacher: eine grüne Heizung + hohe, referenzlose Wäschepflege.
        let ergebnis = pruefe([
            position("heizung", Decimal(1385)),          // 1,65 → grün
            position("waeschepflege", Decimal(1800))     // kein Referenzwert → keine Ampel
        ])
        // Summe 3185 € / 70 / 12 = 3,79 > 3,68 → Gesamt mindestens Gelb.
        #expect(ergebnis.gesamtStufe >= .gelb)
        #expect(ergebnis.gesamtHinweisKeys.contains("ampel.hinweis.gesamtHoch"))
    }

    @Test func gesamtUebernimmtSchlechtesteEinzelstufe() {
        let ergebnis = pruefe([position("versicherung", Decimal(651))])   // rot
        #expect(ergebnis.gesamtStufe == .rot)
    }

    // MARK: Sonderfälle

    @Test func nichtUmlagefaehigeKategorienBekommenKeineAmpel() {
        // Verwaltung läuft über den UmlageCheck — Ampel wäre irreführend.
        let ergebnis = pruefe([position("verwaltung", Decimal(150))])
        #expect(ergebnis.einzel.isEmpty)
        // Aber in der Gesamtsumme steckt der Betrag trotzdem.
        #expect(ergebnis.gesamtEurProQmMonat > 0)
    }

    @Test func ohneReferenzwertKeineStufe() {
        let ergebnis = pruefe([position("waeschepflege", Decimal(120))])
        #expect(ergebnis.einzel.first?.stufe == nil)
    }

    @Test func unbekannteKategorieWirdUebersprungen() {
        let ergebnis = pruefe([position("gibt-es-nicht", Decimal(100))])
        #expect(ergebnis.einzel.isEmpty)
    }

    @Test func wasserKombiHinweisNurBeiGetrennterEntwaesserung() {
        let getrennt = pruefe([
            position("wasser", Decimal(200)),
            position("entwaesserung", Decimal(150))
        ])
        let wasser = getrennt.einzel.first { $0.kategorieID == "wasser" }
        #expect(wasser?.hinweisKeys.contains("ampel.hinweis.wasserKombi") == true)

        let kombiniert = pruefe([position("wasser", Decimal(240))])
        #expect(kombiniert.einzel.first?.hinweisKeys.isEmpty == true)
    }

    @Test func divisionHelper() {
        let ergebnis = AmpelCheck.teile(Decimal(260), durch: Decimal(840))
        // 260 / 840 = 0,3095…
        #expect(ergebnis == Decimal(string: "0.3095")!)
        #expect(AmpelCheck.teile(Decimal(1), durch: Decimal(0)) == 0)
    }
}
