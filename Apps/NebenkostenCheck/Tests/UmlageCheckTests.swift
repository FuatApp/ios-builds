import Foundation
import Testing
@testable import NebenkostenCheck

/// Unit-Tests für den Umlagefähigkeits-Check (CONTENT.md Kapitel 1 Teil B).
struct UmlageCheckTests {

    private func position(_ kategorieID: String, _ betrag: Decimal,
                          bezeichnung: String = "Test") -> UmlageCheck.PositionInput {
        .init(id: UUID(), kategorieID: kategorieID,
              bezeichnung: bezeichnung, mieteranteil: betrag)
    }

    @Test func verwaltungWirdGeflaggt() {
        let befunde = UmlageCheck.pruefe(positionen: [position("verwaltung", 150)])
        #expect(befunde.count == 1)
        #expect(befunde.first?.art == .nichtUmlagefaehig)
    }

    @Test func alleKlassikerWerdenGeflaggt() {
        let klassiker = ["verwaltung", "instandhaltung", "bankgebuehren", "portoBuero",
                         "leerstand", "mietausfallwagnis", "anschaffung",
                         "versicherungPersoenlich", "einmalleistungen"]
        let befunde = UmlageCheck.pruefe(positionen: klassiker.map { position($0, 10) })
        #expect(befunde.count == klassiker.count)
        #expect(befunde.allSatisfy { $0.art == .nichtUmlagefaehig })
    }

    @Test func katalogPositionenWerdenNichtGeflaggt() {
        let befunde = UmlageCheck.pruefe(positionen: [
            position("grundsteuer", 158),
            position("heizung", 1064),
            position("hauswart", 322)
        ])
        #expect(befunde.isEmpty)
    }

    @Test func sonstigeIstNurWennVereinbart() {
        let befunde = UmlageCheck.pruefe(positionen: [position("sonstige", 60)])
        #expect(befunde.first?.art == .nurWennVereinbart)
    }

    @Test func wachdienstIstStrittig() {
        let befunde = UmlageCheck.pruefe(positionen: [position("wachdienst", 80)])
        #expect(befunde.first?.art == .haeufigStrittig)
    }

    @Test func unbekannteKategorieWirdUebersprungen() {
        let befunde = UmlageCheck.pruefe(positionen: [position("gibt-es-nicht", 99)])
        #expect(befunde.isEmpty)
    }

    @Test func summeZaehltNurNichtUmlagefaehige() {
        let befunde = UmlageCheck.pruefe(positionen: [
            position("verwaltung", 150),
            position("bankgebuehren", 12),
            position("sonstige", 60),     // nurWennVereinbart — zählt nicht
            position("wachdienst", 80)    // strittig — zählt nicht
        ])
        #expect(UmlageCheck.summeAuffaellig(befunde) == 162)
    }

    /// Sicherung gegen Katalog-Regressionen: der Katalog enthält alle 17 BetrKV-
    /// Positionen (inkl. Zerlegungen) + die Klassiker-Liste, IDs eindeutig.
    @Test func katalogIstVollstaendigUndEindeutig() {
        let ids = BetrKVKatalog.alle.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(BetrKVKatalog.umlagefaehige.count == 20)
        #expect(BetrKVKatalog.nichtUmlagefaehige.count == 10)
        // Jede Kategorie hat eine Rechtsgrundlagen-Angabe.
        #expect(BetrKVKatalog.alle.allSatisfy { !$0.rechtsgrundlage.isEmpty })
    }
}
