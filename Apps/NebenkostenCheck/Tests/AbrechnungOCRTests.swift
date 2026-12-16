import Foundation
import Testing
@testable import NebenkostenCheck

/// Unit-Tests für die OCR-Heuristik (pure Funktion `extract`) und den BetragParser.
/// Vision selbst wird NICHT getestet (Simulator/CI) — nur die deterministische
/// Zeilen-Auswertung.
struct AbrechnungOCRTests {

    // MARK: BetragParser

    @Test func parserDeutschesFormat() {
        #expect(BetragParser.parse("1.234,56") == Decimal(string: "1234.56"))
        #expect(BetragParser.parse("260,40 €") == Decimal(string: "260.40"))
        #expect(BetragParser.parse("84,00") == Decimal(84))
    }

    @Test func parserEnglischesFormat() {
        #expect(BetragParser.parse("1,234.56") == Decimal(string: "1234.56"))
    }

    @Test func parserMuell() {
        #expect(BetragParser.parse("") == nil)
        #expect(BetragParser.parse("abc") == nil)
    }

    // MARK: Zeilen-Extraktion

    @Test func typischeTabellenzeileWirdErkannt() {
        let zeilen = AbrechnungOCR.extract(from: ["Grundsteuer 1.234,56 158,32"])
        #expect(zeilen.count == 1)
        // Letzter Betrag der Zeile = Mieteranteil-Spalte.
        #expect(zeilen.first?.betrag == Decimal(string: "158.32"))
        #expect(zeilen.first?.kategorieID == "grundsteuer")
        #expect(zeilen.first?.bezeichnung == "Grundsteuer")
    }

    @Test func signalwortZuordnungSpezifischVorGenerisch() {
        let abwasser = AbrechnungOCR.extract(from: ["Abwasser / Kanalgebühren 148,20"])
        #expect(abwasser.first?.kategorieID == "entwaesserung")

        let warmwasser = AbrechnungOCR.extract(from: ["Warmwasser 210,00"])
        #expect(warmwasser.first?.kategorieID == "warmwasser")

        let kaltwasser = AbrechnungOCR.extract(from: ["Kaltwasser 99,10"])
        #expect(kaltwasser.first?.kategorieID == "wasser")

        let wartung = AbrechnungOCR.extract(from: ["Heizungswartung 92,00"])
        #expect(wartung.first?.kategorieID == "heizungswartung")

        let heizung = AbrechnungOCR.extract(from: ["Heizkosten lt. Einzelabrechnung 1.064,00"])
        #expect(heizung.first?.kategorieID == "heizung")
    }

    @Test func klassikerWerdenZugeordnet() {
        let verwaltung = AbrechnungOCR.extract(from: ["Verwaltungskosten 150,00"])
        #expect(verwaltung.first?.kategorieID == "verwaltung")

        let reparatur = AbrechnungOCR.extract(from: ["Reparatur Haustür 480,00"])
        #expect(reparatur.first?.kategorieID == "instandhaltung")
    }

    @Test func unbekannteBezeichnungOhneKategorie() {
        let zeilen = AbrechnungOCR.extract(from: ["Objektbetreuung Sondervertrag 75,00"])
        #expect(zeilen.count == 1)
        #expect(zeilen.first?.kategorieID == nil)
    }

    @Test func summenzeilenWerdenAusgeschlossen() {
        let zeilen = AbrechnungOCR.extract(from: [
            "Gesamtsumme 3.145,00",
            "Ihre Vorauszahlungen 2.760,00",
            "Nachzahlung 385,00",
            "Saldo zu Ihren Lasten 385,00"
        ])
        #expect(zeilen.isEmpty)
    }

    @Test func zeilenOhneBetragWerdenIgnoriert() {
        let zeilen = AbrechnungOCR.extract(from: [
            "Betriebskostenabrechnung 2024",
            "Zeitraum 01.01.2024 - 31.12.2024",
            "Musterstraße 12, 12345 Berlin"
        ])
        // Datums-/Adressfragmente sind keine Beträge (Regex verlangt ,dd-Ende
        // ohne Folgeziffern; „Datum"/„Seite" stehen zusätzlich auf der Ausschlussliste).
        #expect(zeilen.isEmpty)
    }

    @Test func reineZahlenzeileOhneTextWirdIgnoriert() {
        let zeilen = AbrechnungOCR.extract(from: ["123,45", "77,10 88,20"])
        #expect(zeilen.isEmpty)
    }

    @Test func prozentwerteSindKeineBetraege() {
        let zeilen = AbrechnungOCR.extract(from: ["Verbrauchsanteil 70,00 %"])
        #expect(zeilen.isEmpty)
    }

    @Test func mehrereZeilenBleibenInReihenfolge() {
        let zeilen = AbrechnungOCR.extract(from: [
            "Grundsteuer 158,32",
            "Müllbeseitigung 139,00",
            "Hauswart 322,00"
        ])
        #expect(zeilen.map(\.kategorieID) == ["grundsteuer", "muellbeseitigung", "hauswart"])
        #expect(zeilen.map(\.betrag) == [Decimal(string: "158.32")!, Decimal(139), Decimal(322)])
    }
}
