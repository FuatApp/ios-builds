import Foundation

/// Zentrale Formatierung — Beträge sind immer EUR (deutsches Mietrecht),
/// Zahlen-/Datumsformate folgen der App-Sprache.
enum Format {

    static func eur(_ value: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "EUR"
        formatter.locale = .current
        return formatter.string(from: value as NSDecimalNumber) ?? "\(value) €"
    }

    /// "0,31" — reiner Zahlwert mit 2 Nachkommastellen (für €/m²·Monat-Spalten).
    static func zahl(_ value: Decimal, nachkommastellen: Int = 2) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = nachkommastellen
        formatter.maximumFractionDigits = nachkommastellen
        formatter.locale = .current
        return formatter.string(from: value as NSDecimalNumber) ?? "\(value)"
    }

    static func datum(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        formatter.locale = .current
        return formatter.string(from: date)
    }

    /// Kurzdatum für Zeiträume, z. B. "01.01.2024".
    static func datumKurz(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        formatter.locale = .current
        return formatter.string(from: date)
    }
}
