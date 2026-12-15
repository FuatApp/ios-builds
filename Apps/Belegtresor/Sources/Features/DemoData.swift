import Foundation
import SwiftData

/// Demo-Inhalte für Store-Screenshots. Wird NUR mit dem Launch-Argument
/// `-uiScreenshots` befüllt (Screenshot-CI) — nie im normalen Betrieb.
@MainActor
enum DemoData {

    static func seedIfRequested(into container: ModelContainer) {
        guard CommandLine.arguments.contains("-uiScreenshots") else { return }
        let context = container.mainContext
        let existing = (try? context.fetchCount(FetchDescriptor<PurchaseItem>())) ?? 0
        guard existing == 0 else { return }

        let cal = Calendar.current
        func monthsAgo(_ n: Int, days: Int = 0) -> Date {
            let d = cal.date(byAdding: .month, value: -n, to: .now) ?? .now
            return cal.date(byAdding: .day, value: -days, to: d) ?? d
        }

        // Realistischer Haushalt: bald ablaufende Fristen zuerst sichtbar; Seriennummern
        // fürs Detail/Claim-PDF; ein „Nur Beleg"-Eintrag (Steuerbeleg) zeigt die neue Sektion.
        let items: [(String, String, Date, Decimal, PurchaseCategory, Int, String)] = [
            ("iPhone 15", "Media Store", monthsAgo(23, days: 12), 949.00, .electronics, 24, "F2LN8Q3KP1"),
            ("Waschmaschine EcoBubble", "Haushalt24", monthsAgo(23, days: 2), 649.00, .household, 24, "WW90-4821-DE"),
            ("Akkuschrauber PSR 18", "Baumarkt Nord", monthsAgo(21), 129.95, .tools, 24, ""),
            ("Espressomaschine Barista", "Kaffeewelt", monthsAgo(14), 449.00, .household, 24, ""),
            ("4K Fernseher 55\"", "Media Store", monthsAgo(9), 799.00, .electronics, 24, "SN55X90L2044"),
            ("E-Bike Trekking", "Radhaus", monthsAgo(7), 2499.00, .other, 24, "RB-2025-11873"),
            ("Sofa Malmö", "Wohnidee", monthsAgo(5), 1299.00, .furniture, 24, ""),
            ("Laufschuhe Cloudrun", "Sportarena", monthsAgo(3), 159.95, .clothing, 24, ""),
            ("Kopfhörer NC-700", "Media Store", monthsAgo(1), 279.00, .electronics, 24, ""),
            ("Steuerbeleg Büromaterial", "Schreibwaren Mayer", monthsAgo(2), 89.90, .other, 0, ""),
        ]
        for (name, retailer, date, price, cat, months, serial) in items {
            context.insert(PurchaseItem(name: name, retailer: retailer, purchaseDate: date,
                                        price: price, category: cat, warrantyMonths: months,
                                        serialNumber: serial))
        }
        try? context.save()
    }
}
