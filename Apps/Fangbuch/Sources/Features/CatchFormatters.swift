import Foundation

/// Längen-/Gewichts-Formatierung + Parsing (§5.5). V1 bewusst metrisch, kein Einheiten-Umschalter.
enum CatchFormatters {

    // MARK: - Anzeige

    /// `< 1000 g` → „850 g"; sonst kg mit max. 2 Nachkommastellen und Locale-Trennzeichen
    /// („2,45 kg" DE / "2.45 kg" EN).
    static func weightText(grams: Int, locale: Locale = .current) -> String {
        if grams < 1000 {
            return "\(grams) g"
        }
        let kilograms = Double(grams) / 1000.0
        let number = kilograms.formatted(
            .number.precision(.fractionLength(0...2)).grouping(.never).locale(locale)
        )
        return "\(number) kg"
    }

    /// 1 Nachkommastelle + „cm" („45,5 cm").
    static func lengthText(cm: Double, locale: Locale = .current) -> String {
        let number = cm.formatted(
            .number.precision(.fractionLength(1)).grouping(.never).locale(locale)
        )
        return "\(number) cm"
    }

    // MARK: - Parsing (Komma UND Punkt akzeptieren, §4.1)

    /// „45,5" oder „45.5" → 45.5 — Komma-Normalisierung wie SideLedger QuickAddSheet.
    static func parseDecimal(_ text: String) -> Double? {
        let normalized = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !normalized.isEmpty else { return nil }
        return Double(normalized)
    }

    /// Längen-Eingabe in cm, gültiger Bereich 1–350 (§4.1); sonst nil.
    static func parseLengthCm(_ text: String) -> Double? {
        guard let value = parseDecimal(text), (1.0...350.0).contains(value) else { return nil }
        return value
    }

    /// kg-Eingabe „2,45" → 2450 g (gerundet).
    static func gramsFromKilogramInput(_ text: String) -> Int? {
        guard let kilograms = parseDecimal(text) else { return nil }
        let grams = Int((kilograms * 1000).rounded())
        return validatedGrams(grams)
    }

    /// g-Eingabe „850" → 850 g.
    static func gramsFromGramInput(_ text: String) -> Int? {
        guard let value = parseDecimal(text) else { return nil }
        return validatedGrams(Int(value.rounded()))
    }

    /// Gültiger Bereich 1–200 000 g (§4.1); sonst nil.
    private static func validatedGrams(_ grams: Int) -> Int? {
        (1...200_000).contains(grams) ? grams : nil
    }

    // MARK: - Kurzformen für Listen-Zeilen

    /// „45,5 cm · 1,2 kg" — nur belegte Maße; beide leer → nil.
    static func measurementsShort(lengthCm: Double?, weightGrams: Int?,
                                  locale: Locale = .current) -> String? {
        var parts: [String] = []
        if let lengthCm {
            parts.append(lengthText(cm: lengthCm, locale: locale))
        }
        if let weightGrams {
            parts.append(weightText(grams: weightGrams, locale: locale))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
