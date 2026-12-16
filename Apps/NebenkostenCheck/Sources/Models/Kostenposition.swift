import Foundation
import SwiftData

/// Umlageschlüssel einer Kostenposition (§ 556a BGB).
enum Umlageschluessel: String, CaseIterable, Sendable {
    case wohnflaeche
    case personen
    case einheiten
    case verbrauch
    case unbekannt

    var titelKey: String { "schluessel.\(rawValue)" }
}

/// Eine Kostenzeile aus der Abrechnung: Kategorie-Referenz + Beträge + Schlüssel.
@Model
final class Kostenposition {
    @Attribute(.unique) var id: UUID
    /// ID im `BetrKVKatalog` — bewusst als String persistiert (Katalog kann nach
    /// Steuerberater-Review wachsen, alte Daten bleiben lesbar).
    var kategorieID: String
    /// Original-Bezeichnung aus der Abrechnung (z. B. „Hausreinigung lt. Vertrag").
    var bezeichnung: String
    /// Anteil des Mieters in EUR (Pflicht — Basis aller Checks).
    var mieteranteil: Decimal
    /// Gesamtkosten des Hauses in EUR (optional, R5-Mindestangabe).
    var gesamtkosten: Decimal?
    var umlageschluesselRaw: String
    /// Ausgewiesener Arbeits-/Lohnkostenanteil in EUR (optional) — einzige zulässige
    /// Basis für §35a bei gemischten Positionen (BMF 2016 Rz. 39–40, keine Schätzung!).
    var lohnanteil: Decimal?
    var sortOrder: Int
    var abrechnung: Abrechnung?

    init(kategorieID: String,
         bezeichnung: String,
         mieteranteil: Decimal,
         gesamtkosten: Decimal? = nil,
         umlageschluessel: Umlageschluessel = .unbekannt,
         lohnanteil: Decimal? = nil,
         sortOrder: Int = 0) {
        self.id = UUID()
        self.kategorieID = kategorieID
        self.bezeichnung = bezeichnung
        self.mieteranteil = mieteranteil
        self.gesamtkosten = gesamtkosten
        self.umlageschluesselRaw = umlageschluessel.rawValue
        self.lohnanteil = lohnanteil
        self.sortOrder = sortOrder
    }

    var umlageschluessel: Umlageschluessel {
        Umlageschluessel(rawValue: umlageschluesselRaw) ?? .unbekannt
    }

    var kategorie: BetrKVKategorie? {
        BetrKVKatalog.kategorie(id: kategorieID)
    }
}
