import Foundation
import Testing
@testable import NebenkostenCheck

/// Unit-Tests für den §35a-Extraktor (CONTENT.md Kapitel 3): Summenbildung je
/// Kategorie, harte Kein-Schätzen-Regel (BMF Rz. 40), Deckelung der Beispielrechnung.
struct Para35aExtraktorTests {

    private func position(_ kategorieID: String, _ betrag: Decimal,
                          lohnanteil: Decimal? = nil,
                          bezeichnung: String = "Test") -> Para35aExtraktor.PositionInput {
        .init(id: UUID(), kategorieID: kategorieID, bezeichnung: bezeichnung,
              mieteranteil: betrag, lohnanteil: lohnanteil)
    }

    // MARK: Modellrechnung aus CONTENT.md 3.3 Nr. 3

    @Test func modellrechnungAusContentDokument() {
        // Hausmeister 180 + Reinigung 95 + Garten 60 + Winterdienst 40 = 375 (hhnDL)
        // Schornsteinfeger 35 + Heizungswartung (Lohn 90) + Aufzugswartung (Lohn 110)
        // = 235 (Handwerker) → 20 % = 75 + 47 = 122 €.
        let ergebnis = Para35aExtraktor.extrahiere(positionen: [
            position("hauswart", 180),
            position("gebaeudereinigung", 95),
            position("gartenpflege", 60),
            position("winterdienst", 40),
            position("schornsteinfeger", 35),
            position("heizungswartung", 120, lohnanteil: 90),
            position("aufzug", 200, lohnanteil: 110)
        ])
        #expect(ergebnis.summeHaushaltsnah == 375)
        #expect(ergebnis.summeHandwerker == 235)
        #expect(ergebnis.beispielErmaessigung == 122)
        #expect(ergebnis.ohneLohnanteil.isEmpty)
    }

    // MARK: Kein-Schätzen-Regel (BMF Rz. 39–40)

    @Test func wartungOhneLohnanteilWirdNichtAngesetzt() {
        let ergebnis = Para35aExtraktor.extrahiere(positionen: [
            position("heizungswartung", 120),
            position("aufzug", 200)
        ])
        #expect(ergebnis.summeHandwerker == 0)
        #expect(ergebnis.ohneLohnanteil.count == 2)
        #expect(ergebnis.ohneLohnanteil.allSatisfy {
            $0.hinweisKey == "para35a.hinweis.aufschluesselung"
        })
    }

    @Test func lohnanteilWirdAufMieteranteilGedeckelt() {
        // Tippfehler-Schutz: Lohnanteil > Gesamtbetrag → nur der Mieteranteil zählt.
        let ergebnis = Para35aExtraktor.extrahiere(positionen: [
            position("heizungswartung", 100, lohnanteil: 150)
        ])
        #expect(ergebnis.summeHandwerker == 100)
    }

    // MARK: Kategorien-Zuordnung

    @Test func schornsteinfegerZaehltVollOhneLohnanteil() {
        // Seit BFH VI R 1/13 voll begünstigt inkl. Messung — keine Aufteilung nötig.
        let ergebnis = Para35aExtraktor.extrahiere(positionen: [
            position("schornsteinfeger", 42)
        ])
        #expect(ergebnis.summeHandwerker == 42)
        #expect(ergebnis.ohneLohnanteil.isEmpty)
    }

    @Test func winterdienstTraegtGehwegHinweis() {
        let ergebnis = Para35aExtraktor.extrahiere(positionen: [
            position("winterdienst", 40)
        ])
        #expect(ergebnis.haushaltsnah.first?.hinweisKey == "para35a.hinweis.gehweg")
    }

    @Test func ungezieferLaeuftAlsEinzelfall() {
        let ergebnis = Para35aExtraktor.extrahiere(positionen: [
            position("ungeziefer", 30)
        ])
        #expect(ergebnis.summeHaushaltsnah == 30)
        #expect(ergebnis.haushaltsnah.first?.hinweisKey == "para35a.hinweis.einzelfall")
    }

    @Test func nichtBeguenstigteKategorienFallenRaus() {
        let ergebnis = Para35aExtraktor.extrahiere(positionen: [
            position("grundsteuer", 158),
            position("wasser", 248),
            position("muellbeseitigung", 139),
            position("versicherung", 304),
            position("heizung", 1064),
            position("verwaltung", 150)
        ])
        #expect(ergebnis.istLeer)
        #expect(ergebnis.beispielErmaessigung == 0)
    }

    @Test func nullUndNegativBetraegeWerdenIgnoriert() {
        let ergebnis = Para35aExtraktor.extrahiere(positionen: [
            position("hauswart", 0),
            position("gartenpflege", -10)
        ])
        #expect(ergebnis.istLeer)
    }

    @Test func unbekannteKategorieWirdUebersprungen() {
        let ergebnis = Para35aExtraktor.extrahiere(positionen: [
            position("gibt-es-nicht", 100)
        ])
        #expect(ergebnis.istLeer)
    }

    // MARK: Deckelung der Beispielrechnung (§ 35a Abs. 2: max. 4.000 / Abs. 3: max. 1.200)

    @Test func beispielErmaessigungWirdGedeckelt() {
        // 25.000 € haushaltsnah → 20 % = 5.000, gedeckelt auf 4.000.
        // 10.000 € Schornsteinfeger → 20 % = 2.000, gedeckelt auf 1.200.
        let ergebnis = Para35aExtraktor.extrahiere(positionen: [
            position("hauswart", 25_000),
            position("schornsteinfeger", 10_000)
        ])
        #expect(ergebnis.beispielErmaessigung == 5200)
    }
}
