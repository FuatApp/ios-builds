import Foundation
import SwiftData

/// Ein Gewässer (§4.2), z. B. „Vereinssee Erft". Anlage ist Free und unbegrenzt.
@Model
final class Water {
    @Attribute(.unique) var id: UUID
    /// Pflicht.
    var name: String
    /// „Meine Regeln" — EIGENE Notizen des Nutzers (Schonzeiten/Mindestmaße laut SEINER
    /// Gewässerordnung, §0.1). Reiner Freitext, keine App-Inhalte, keine Rechtsauskunft.
    var rulesNotes: String?
    /// Allgemeine Notizen (Zugang, Parkplatz, …).
    var notes: String?
    var createdAt: Date
    /// Lösch-Regel in der UI: Gewässer mit Fängen können NICHT gelöscht werden (§4.2) —
    /// das .nullify greift daher praktisch nie, verhindert aber Datenverlust.
    @Relationship(deleteRule: .nullify, inverse: \Catch.water)
    var catches: [Catch]
    /// Ausflüge an diesem Gewässer (B1); nullify — Trips überleben eine Gewässer-Löschung
    /// nicht sinnvoll, aber die Lösch-Regel der UI (nur ohne Fänge) bleibt maßgeblich.
    @Relationship(deleteRule: .nullify, inverse: \Trip.water)
    var trips: [Trip]
    /// Strukturierte NUTZER-Regeln je Art (B3); cascade — Regeln sterben mit dem Gewässer.
    @Relationship(deleteRule: .cascade, inverse: \SpeciesRule.water)
    var speciesRules: [SpeciesRule]

    init(id: UUID = UUID(),
         name: String,
         rulesNotes: String? = nil,
         notes: String? = nil,
         createdAt: Date = .now,
         catches: [Catch] = [],
         trips: [Trip] = [],
         speciesRules: [SpeciesRule] = []) {
        self.id = id
        self.name = name
        self.rulesNotes = rulesNotes
        self.notes = notes
        self.createdAt = createdAt
        self.catches = catches
        self.trips = trips
        self.speciesRules = speciesRules
    }
}
