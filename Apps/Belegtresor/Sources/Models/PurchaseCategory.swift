import Foundation

/// Kauf-Kategorien — schema-stabil als rawValue persistiert.
enum PurchaseCategory: String, Codable, CaseIterable, Identifiable {
    case electronics, household, furniture, tools, clothing, other

    var id: String { rawValue }

    /// Localizable-Key des Anzeigenamens (DE/EN).
    var titleKey: String { "category.\(rawValue)" }

    /// SF Symbol der Kategorie.
    var symbol: String {
        switch self {
        case .electronics: "tv"                       // Elektronik
        case .household:   "washer"                   // Haushalt
        case .furniture:   "sofa"                     // Möbel
        case .tools:       "wrench.and.screwdriver"   // Werkzeug
        case .clothing:    "tshirt"                   // Kleidung
        case .other:       "shippingbox"              // Sonstiges
        }
    }

    /// Lokalisierter Anzeigename (für Suche und PDF/CSV-Aufrufer, die Strings brauchen).
    var localizedTitle: String {
        NSLocalizedString(titleKey, comment: "")
    }
}
