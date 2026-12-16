import Foundation
import SwiftData

/// Eine Nebenkostenabrechnung (ein Abrechnungszeitraum, eine Wohnung).
/// Free: genau 1 Abrechnung; Pro: mehrere (Wohnungen/Jahre).
@Model
final class Abrechnung {
    @Attribute(.unique) var id: UUID
    /// Nutzer-Titel, z. B. „Musterstraße 12" — Default wird aus dem Jahr gebaut.
    var titel: String
    /// Abrechnungszeitraum laut Kopfzeile der Abrechnung.
    var zeitraumBeginn: Date
    var zeitraumEnde: Date
    /// Zugang beim Mieter (maßgeblich für beide 12-Monats-Fristen, § 556 Abs. 3 BGB).
    var zugangsdatum: Date
    /// Wohnfläche der eigenen Wohnung in m² (für EUR/m²/Monat).
    var wohnflaeche: Double
    /// Tatsächlich geleistete Vorauszahlungen im Zeitraum (Summe, EUR) — optional,
    /// für den Vorauszahlungs-Abgleich (Fehler-Klassiker #6).
    var vorauszahlungenGeleistet: Decimal?
    /// In der Abrechnung abgezogene Vorauszahlungen (EUR) — optional.
    var vorauszahlungenAbgezogen: Decimal?
    var createdAt: Date
    @Relationship(deleteRule: .cascade, inverse: \Kostenposition.abrechnung)
    var positionen: [Kostenposition] = []

    init(titel: String,
         zeitraumBeginn: Date,
         zeitraumEnde: Date,
         zugangsdatum: Date,
         wohnflaeche: Double,
         vorauszahlungenGeleistet: Decimal? = nil,
         vorauszahlungenAbgezogen: Decimal? = nil) {
        self.id = UUID()
        self.titel = titel
        self.zeitraumBeginn = zeitraumBeginn
        self.zeitraumEnde = zeitraumEnde
        self.zugangsdatum = zugangsdatum
        self.wohnflaeche = max(1, wohnflaeche)   // nie 0 — Division!
        self.vorauszahlungenGeleistet = vorauszahlungenGeleistet
        self.vorauszahlungenAbgezogen = vorauszahlungenAbgezogen
        self.createdAt = .now
    }

    /// Summe der Mieteranteile aller Positionen.
    var summeMieteranteile: Decimal {
        positionen.reduce(Decimal(0)) { $0 + $1.mieteranteil }
    }
}
