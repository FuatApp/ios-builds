import Testing
import Foundation
@testable import Belegtresor

/// RFC-4180-Konformität + Locale-Unabhängigkeit des Archiv-Exports.
@Suite("CSVExporter")
struct CSVExporterTests {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin") ?? .current
        return cal
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    @Test func headerLineIsExact() {
        let csv = CSVExporter.csv(items: [], now: date(2026, 7, 6), calendar: calendar)
        let lines = csv.components(separatedBy: "\r\n")
        #expect(lines.first == "Name,Retailer,SerialNumber,PurchaseDate,Price,Category,WarrantyMonths,ExtraWarrantyMonths,WarrantyEnd,Status,Note")
    }

    @Test func exportsSerialNumberColumn() {
        let item = PurchaseItem(name: "Kamera", retailer: "Fotohaus",
                                purchaseDate: date(2026, 3, 15),
                                price: Decimal(string: "899")!,
                                category: .electronics, warrantyMonths: 24,
                                serialNumber: "SN-4711-X")
        let csv = CSVExporter.csv(items: [item], now: date(2026, 7, 6), calendar: calendar)
        #expect(csv.contains("Kamera,Fotohaus,SN-4711-X,2026-03-15"))
    }

    @Test func receiptOnlyRowHasStatusAndEmptyWarrantyEnd() {
        // 0 Garantie-Monate = „Nur Beleg": Status receiptOnly, WarrantyEnd leer
        // (kein irreführendes Datum), NICHT expired.
        let item = PurchaseItem(name: "Steuerbeleg", retailer: "Schreibwaren",
                                purchaseDate: date(2026, 3, 15),
                                price: Decimal(string: "89.90")!,
                                category: .other, warrantyMonths: 0)
        let csv = CSVExporter.csv(items: [item], now: date(2026, 7, 6), calendar: calendar)
        let row = csv.components(separatedBy: "\r\n")[1]
        #expect(row.contains("receiptOnly"))
        #expect(!row.contains("expired"))
        // WarrantyEnd-Feld (Position 9 von 11) ist leer.
        #expect(row.components(separatedBy: ",")[8].isEmpty)
    }

    @Test func quotesFieldsWithCommaQuoteAndNewline() {
        // Direkt die Escaping-Regeln (RFC 4180).
        #expect(CSVExporter.escaped("plain") == "plain")
        #expect(CSVExporter.escaped("a,b") == "\"a,b\"")
        #expect(CSVExporter.escaped("say \"hi\"") == "\"say \"\"hi\"\"\"")
        #expect(CSVExporter.escaped("line1\nline2") == "\"line1\nline2\"")

        // Und einmal im Ganzen: Name mit Komma+Quote, Notiz mit Zeilenumbruch.
        let item = PurchaseItem(name: "Monitor 27\", 4K",
                                retailer: "Elektro, GmbH",
                                purchaseDate: date(2026, 3, 15),
                                price: Decimal(string: "299.99")!,
                                category: .electronics,
                                warrantyMonths: 24,
                                note: "Zeile 1\nZeile 2")
        let csv = CSVExporter.csv(items: [item], now: date(2026, 7, 6), calendar: calendar)
        #expect(csv.contains("\"Monitor 27\"\", 4K\""))
        #expect(csv.contains("\"Elektro, GmbH\""))
        #expect(csv.contains("\"Zeile 1\nZeile 2\""))
    }

    @Test func usesISODatesAndPointDecimalIndependentOfLocale() {
        let item = PurchaseItem(name: "Laptop",
                                retailer: "Store",
                                purchaseDate: date(2026, 3, 15),
                                price: Decimal(string: "1234.56")!,
                                category: .electronics,
                                warrantyMonths: 24)
        let csv = CSVExporter.csv(items: [item], now: date(2026, 7, 6), calendar: calendar)
        let lines = csv.components(separatedBy: "\r\n")
        #expect(lines.count == 2)
        let row = lines[1]
        // ISO-8601-Daten (Kauf + berechnetes Ende) und Punkt-Dezimalpreis.
        #expect(row.contains("2026-03-15"))
        #expect(row.contains("2028-03-15"))
        #expect(row.contains("1234.56"))
        #expect(!row.contains("1234,56"))
        // Roh-Bezeichner statt lokalisierter Strings.
        #expect(row.contains("electronics"))
        #expect(row.contains("active"))
    }

    @Test func fileNameContainsISODay() {
        let name = CSVExporter.fileName(now: date(2026, 7, 6), calendar: calendar)
        #expect(name == "Belegtresor-Export-2026-07-06.csv")
    }
}
