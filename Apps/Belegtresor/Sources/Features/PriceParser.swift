import Foundation

/// Ein Parser für Geldbeträge in deutscher UND englischer Schreibweise, inkl. Tausendertrennern:
/// "1.234,56" → 1234.56, "1,234.56" → 1234.56, "12,99" → 12.99, "1.234" → 1234.
/// Wird vom Preisfeld (Einfügen aus Mail/Rechnung!) und der Beleg-Texterkennung geteilt.
enum PriceParser {

    /// `nil`, wenn der Text keine Zahl enthält oder nicht eindeutig parsebar ist.
    static func parse(_ text: String) -> Decimal? {
        // Währungszeichen, Buchstaben und Leerzeichen raus — nur Ziffern, Trenner, Vorzeichen.
        let kept = text.filter { $0.isNumber || $0 == "," || $0 == "." || $0 == "-" }
        guard kept.contains(where: \.isNumber) else { return nil }

        let commas = kept.filter { $0 == "," }.count
        let dots = kept.filter { $0 == "." }.count
        var normalized = kept

        if commas > 0, dots > 0 {
            // Beide Trenner: der LETZTE ist der Dezimaltrenner ("1.234,56" wie "1,234.56").
            let decimalSep: Character = kept.lastIndex(of: ",")! > kept.lastIndex(of: ".")! ? "," : "."
            let thousandsSep: Character = decimalSep == "," ? "." : ","
            normalized = kept
                .replacingOccurrences(of: String(thousandsSep), with: "")
                .replacingOccurrences(of: String(decimalSep), with: ".")
        } else if commas + dots > 0 {
            let sep: Character = commas > 0 ? "," : "."
            let afterLast = kept.distance(from: kept.index(after: kept.lastIndex(of: sep)!),
                                          to: kept.endIndex)
            if commas + dots > 1 || afterLast == 3 {
                // Mehrfach oder exakt Dreiergruppe → Tausendertrenner ("1.234" / "1,234,567").
                normalized = kept.replacingOccurrences(of: String(sep), with: "")
            } else {
                normalized = kept.replacingOccurrences(of: String(sep), with: ".")
            }
        }

        return Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX"))
    }
}
