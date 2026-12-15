import Foundation

/// Archiv-Export (Pro): RFC-4180-CSV, bewusst NICHT lokalisiert — ISO-8601-Daten,
/// Punkt-Dezimalpreis und die rohen Kategorie-/Status-Bezeichner sind maschinenlesbar.
enum CSVExporter {

    static let header = "Name,Retailer,SerialNumber,PurchaseDate,Price,Category,WarrantyMonths,ExtraWarrantyMonths,WarrantyEnd,Status,Note"

    static func csv(items: [PurchaseItem], now: Date, calendar: Calendar) -> String {
        let formatter = isoDayFormatter(timeZone: calendar.timeZone)

        var lines = [header]
        for item in items.sorted(by: { $0.purchaseDate < $1.purchaseDate }) {
            let itemStatus = item.warrantyStatus(now: now, calendar: calendar)
            let status: String
            switch itemStatus {
            case .active:       status = "active"
            case .expiringSoon: status = "expiringSoon"
            case .expired:      status = "expired"
            case .receiptOnly:  status = "receiptOnly"
            }
            // Nur-Beleg-Einträge haben keine Frist — leeres WarrantyEnd statt eines
            // irreführenden Datums (das rechnerische „Ende" wäre das Kaufdatum).
            let endField = itemStatus == .receiptOnly
                ? ""
                : formatter.string(from: item.warrantyEnd(calendar: calendar))
            let fields = [
                item.name,
                item.retailer,
                item.serialNumber,
                formatter.string(from: item.purchaseDate),
                // NSDecimalNumber.stringValue ist locale-unabhängig (Punkt-Dezimal).
                NSDecimalNumber(decimal: item.price).stringValue,
                item.category.rawValue,
                String(item.warrantyMonths),
                String(item.extraWarrantyMonths),
                endField,
                status,
                item.note
            ]
            lines.append(fields.map(escaped).joined(separator: ","))
        }
        // RFC 4180: CRLF als Zeilentrenner.
        return lines.joined(separator: "\r\n")
    }

    /// Dateiname `Belegtresor-Export-<yyyy-MM-dd>.csv`.
    static func fileName(now: Date, calendar: Calendar) -> String {
        "Belegtresor-Export-\(isoDayFormatter(timeZone: calendar.timeZone).string(from: now)).csv"
    }

    /// RFC-4180-Quoting: Felder mit Komma, Anführungszeichen oder Zeilenumbruch werden
    /// gequotet; innere Anführungszeichen verdoppelt.
    static func escaped(_ field: String) -> String {
        let needsQuoting = field.contains(",") || field.contains("\"")
            || field.contains("\n") || field.contains("\r")
        guard needsQuoting else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func isoDayFormatter(timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }
}
