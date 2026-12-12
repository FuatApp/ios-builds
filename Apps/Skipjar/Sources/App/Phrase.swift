import Foundation

/// Texte mit zusammengesetztem Schlüssel (z. B. „vice.sugar.title“). `String(localized:)` mit Interpolation würde
/// einen Format-Schlüssel bilden, deshalb hier der direkte Weg über das Bundle.
enum Phrase {
    static func lookup(_ key: String) -> String {
        Bundle.main.localizedString(forKey: key, value: nil, table: nil)
    }

    static func format(_ key: String, _ values: CVarArg...) -> String {
        String(format: lookup(key), locale: Locale.current, arguments: values)
    }

    /// Geldbetrag in der Währung des Geräts, ohne Nachkommastellen ab 100.
    static func money(_ amount: Double) -> String {
        let currency = Locale.current.currency?.identifier ?? "EUR"
        let digits = amount >= 100 ? 0 : (amount.rounded() == amount ? 0 : 2)
        return amount.formatted(.currency(code: currency).precision(.fractionLength(digits)))
    }

    /// Gramm bzw. Kilogramm, gerundet.
    static func mass(_ grams: Double) -> String {
        if grams >= 1000 {
            return (grams / 1000).formatted(.number.precision(.fractionLength(1))) + " kg"
        }
        return Int(grams.rounded()).formatted() + " g"
    }

    static var german: Bool { (Locale.current.language.languageCode?.identifier ?? "en") == "de" }
}
