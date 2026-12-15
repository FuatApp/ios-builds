import Foundation
import SwiftData

/// Ein Ausflug/Angeltag (B1). Ein Trip OHNE zugeordnete Fänge ist ein „Schneidertag" —
/// genau das, was Gewässerwarte für Erfolgsquote/Angeldruck sehen wollen.
/// Trips sind Free und unbegrenzt (zählen NICHT gegen das 15-Fänge-Limit).
@Model
final class Trip {
    @Attribute(.unique) var id: UUID
    /// Datum inkl. Startzeit (DatePicker ≤ jetzt).
    var date: Date
    /// Optional, Minuten (Stepper in 30-min-Schritten).
    var durationMinutes: Int?
    /// Optional, max. 300 Zeichen (UI-seitig begrenzt).
    var notes: String?
    var createdAt: Date
    /// Pflicht in der UI (wie beim Fang); Modell-seitig optional (Migrations-/Restore-Sicherheit).
    var water: Water?
    /// Explizit zugeordnete Fänge (Zuordnung passiert automatisch beim Fang-Speichern:
    /// gleicher Kalendertag + gleiches Gewässer). Löschen des Trips lässt Fänge bestehen.
    @Relationship(deleteRule: .nullify, inverse: \Catch.trip)
    var catches: [Catch]

    init(id: UUID = UUID(),
         date: Date = .now,
         durationMinutes: Int? = nil,
         notes: String? = nil,
         createdAt: Date = .now,
         water: Water? = nil,
         catches: [Catch] = []) {
        self.id = id
        self.date = date
        self.durationMinutes = durationMinutes
        self.notes = notes
        self.createdAt = createdAt
        self.water = water
        self.catches = catches
    }
}
