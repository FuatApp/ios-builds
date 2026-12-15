import Foundation
import SwiftData

/// Ein Kauf mit Beleg-Fotos und Garantiefrist. Beleg-Bilder liegen als Dateien auf der Platte
/// (`ReceiptImageStore`); SwiftData hält nur Dateinamen.
@Model
final class PurchaseItem {
    @Attribute(.unique) var id: UUID
    var name: String                          // Produktname, Pflichtfeld
    var retailer: String                      // Händler, darf leer sein
    var purchaseDate: Date                    // nie in der Zukunft (Validierung im UI)
    var price: Decimal                        // in Landeswährung des Nutzers, >= 0
    var categoryRaw: String                   // PurchaseCategory.rawValue (schema-stabil)
    var warrantyMonths: Int                   // Default 24 (EU-Gewährleistung), 0...120
    var extraWarrantyMonths: Int              // optionale Zusatzgarantie, Default 0, 0...120
    var note: String                          // Freitext, Default ""
    var serialNumber: String = ""             // optional fürs Claim-PDF; Default "" = leichte Migration
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \ReceiptPhoto.item)
    var photos: [ReceiptPhoto]

    init(
        name: String,
        retailer: String = "",
        purchaseDate: Date = .now,
        price: Decimal = 0,
        category: PurchaseCategory = .other,
        warrantyMonths: Int = 24,
        extraWarrantyMonths: Int = 0,
        note: String = "",
        serialNumber: String = ""
    ) {
        self.id = UUID()
        self.name = name
        self.retailer = retailer
        self.purchaseDate = purchaseDate
        self.price = price
        self.categoryRaw = category.rawValue
        self.warrantyMonths = warrantyMonths
        self.extraWarrantyMonths = extraWarrantyMonths
        self.note = note
        self.serialNumber = serialNumber
        self.createdAt = .now
        self.photos = []
    }

    var category: PurchaseCategory {          // computed, kein Persistenz-Feld
        get { PurchaseCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var totalWarrantyMonths: Int { warrantyMonths + extraWarrantyMonths }
}

// MARK: - Garantie-Convenience (Konvention: end = warrantyEnd(purchaseDate, totalWarrantyMonths))

extension PurchaseItem {
    func warrantyEnd(calendar: Calendar) -> Date {
        WarrantyMath.warrantyEnd(purchaseDate: purchaseDate, months: totalWarrantyMonths, calendar: calendar)
    }

    /// Konvention der App: 0 Garantie-Monate = „Nur Beleg" (z. B. Steuerbeleg, Barquittung) —
    /// KEIN Ablauf, kein Archiv, keine Erinnerungen, zählt nicht in den geschützten Gesamtwert.
    func warrantyStatus(now: Date, calendar: Calendar) -> WarrantyStatus {
        guard totalWarrantyMonths > 0 else { return .receiptOnly }
        return WarrantyMath.status(end: warrantyEnd(calendar: calendar), now: now, calendar: calendar)
    }

    func daysRemaining(now: Date, calendar: Calendar) -> Int {
        WarrantyMath.daysRemaining(until: warrantyEnd(calendar: calendar), now: now, calendar: calendar)
    }
}
