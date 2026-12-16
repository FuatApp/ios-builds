import Foundation
import SwiftData

/// USt-Satz einer Einnahme in Prozentpunkten.
enum VatRate: Int, Codable, CaseIterable {
    case none = 0
    case reduced = 7
    case standard = 19
}

/// Eine erfasste Einnahme (Brutto-Zahlungseingang). Einziges @Model der App (v1-Schema,
/// kein CloudKit, keine Migrationen nötig).
@Model
final class IncomeEntry {
    /// Brutto-Einnahme in **Cent** (empfangener Zahlungseingang inkl. USt).
    /// Immer > 0 — die UI verhindert 0 und negative Werte; es existiert kein Codepfad,
    /// der `amountCents <= 0` persistiert (Edge Case §15.1).
    var amountCents: Int
    /// Zahlungsdatum (Nutzer wählbar, Default heute). Gruppierung/Auswertung nach
    /// Kalendermonat/-jahr in `Calendar.current`.
    var date: Date
    /// Optional: Kunde/Auftraggeber (max. 80 Zeichen, UI-seitig begrenzt).
    var client: String?
    /// Optional: Freitext-Notiz (max. 200 Zeichen, UI-seitig begrenzt).
    var note: String?
    /// USt-Satz dieser Einnahme in Prozentpunkten: 0, 7 oder 19.
    /// Im Kleinunternehmer- und Flat-Modus immer 0.
    var vatRateRaw: Int
    /// `.now` bei Anlage (stabile Zweitsortierung).
    var createdAt: Date

    init(amountCents: Int,
         date: Date = .now,
         client: String? = nil,
         note: String? = nil,
         vatRateRaw: Int = 0) {
        self.amountCents = amountCents
        self.date = date
        self.client = client
        self.note = note
        self.vatRateRaw = vatRateRaw
        self.createdAt = .now
    }

    /// Typisierter Zugriff auf den USt-Satz mit Fallback `.none`.
    var vatRate: VatRate {
        get { VatRate(rawValue: vatRateRaw) ?? .none }
        set { vatRateRaw = newValue.rawValue }
    }
}
