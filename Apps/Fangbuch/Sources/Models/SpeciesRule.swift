import Foundation
import SwiftData

/// Strukturierte NUTZER-eigene Regel je Gewässer und Art (B3): Mindestmaß und/oder
/// jährlich wiederkehrende Schonzeit (Monat/Tag, OHNE Jahr). Alles kommt vom Nutzer
/// selbst — Fangbuch liefert KEINE amtlichen Daten und prüft keine Rechtslage (§0.1).
@Model
final class SpeciesRule {
    @Attribute(.unique) var id: UUID
    /// Pflicht. Freitext + Arten-Chips; Vergleich beim Fang case-insensitiv getrimmt.
    var speciesName: String
    /// Optional, 1–350 cm.
    var minLengthCm: Double?
    /// Schonzeit-Beginn (jährlich): Monat 1–12 / Tag 1–31; beide gesetzt oder beide nil.
    var closedFromMonth: Int?
    var closedFromDay: Int?
    /// Schonzeit-Ende (jährlich, inklusiv); Fenster darf den Jahreswechsel umschließen.
    var closedToMonth: Int?
    var closedToDay: Int?
    /// Optional, max. 120 Zeichen (UI-seitig begrenzt).
    var note: String?
    var createdAt: Date
    /// Inverse via `Water.speciesRules` (cascade: Regeln sterben mit dem Gewässer).
    var water: Water?

    init(id: UUID = UUID(),
         speciesName: String,
         minLengthCm: Double? = nil,
         closedFromMonth: Int? = nil,
         closedFromDay: Int? = nil,
         closedToMonth: Int? = nil,
         closedToDay: Int? = nil,
         note: String? = nil,
         createdAt: Date = .now,
         water: Water? = nil) {
        self.id = id
        self.speciesName = speciesName
        self.minLengthCm = minLengthCm
        self.closedFromMonth = closedFromMonth
        self.closedFromDay = closedFromDay
        self.closedToMonth = closedToMonth
        self.closedToDay = closedToDay
        self.note = note
        self.createdAt = createdAt
        self.water = water
    }

    /// Pure Prüf-Repräsentation (SwiftData-frei, testbar).
    var ruleInput: SpeciesRuleInput {
        SpeciesRuleInput(
            speciesName: speciesName,
            minLengthCm: minLengthCm,
            closedFrom: MonthDay(month: closedFromMonth, day: closedFromDay),
            closedTo: MonthDay(month: closedToMonth, day: closedToDay))
    }
}
