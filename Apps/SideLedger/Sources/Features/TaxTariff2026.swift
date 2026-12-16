import Foundation

/// Einkommensteuer-Grundtarif nach §32a Abs. 1 EStG in der für den
/// Veranlagungszeitraum **2026** geltenden Fassung.
/// ⚠️ JÄHRLICH AKTUALISIEREN: Der Gesetzgeber passt Grundfreibetrag, Zonengrenzen
/// und Koeffizienten i.d.R. jedes Jahr an. NUR diese Struktur ändern (und die
/// Unit-Test-Erwartungswerte) — nirgendwo sonst stehen Tarif-Konstanten.
struct TaxTariff2026 {
    /// Zone 1 (Grundfreibetrag): zvE 0 … 12.348 € → Steuer 0
    static let grundfreibetrag = 12_348
    /// Zone 2 (untere Progressionszone): zvE 12.349 … 17.799 €
    static let zone2UpperBound = 17_799
    static let zone2CoeffA = 914.51      // Faktor vor y²
    static let zone2CoeffB = 1_400.0     // Faktor vor y
    /// Zone 3 (obere Progressionszone): zvE 17.800 … 69.878 €
    static let zone3UpperBound = 69_878
    static let zone3CoeffA = 173.10      // Faktor vor z²
    static let zone3CoeffB = 2_397.0     // Faktor vor z
    static let zone3CoeffC = 1_034.87    // Konstante
    /// Zone 4 (Proportionalzone 42 %): zvE 69.879 … 277.825 €
    static let zone4UpperBound = 277_825
    static let zone4Rate = 0.42
    static let zone4Subtrahend = 11_135.63
    /// Zone 5 („Reichensteuer" 45 %): zvE ab 277.826 €
    static let zone5Rate = 0.45
    static let zone5Subtrahend = 19_470.38
}
