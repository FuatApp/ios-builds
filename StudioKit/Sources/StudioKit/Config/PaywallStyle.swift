import Foundation

/// Optische Variante der Paywall (Review-Risiko 4.3(b): Layouts über die Apps hinweg
/// variieren, nicht pixel-identisch ausliefern).
///
/// WICHTIG: Alle Varianten zeigen dieselben 3.1.2-Pflicht-Elemente identisch prominent —
/// Preis + Abrechnungszeitraum exakt aus dem Store, Trial-Hinweis (nur bei Anspruch),
/// Kauf-Button, Restore-Button, Terms/Privacy-Links, Auto-Renew-Hinweis. Nur die
/// Darstellung von Header und Benefits unterscheidet sich.
public enum PaywallStyle: String, Sendable {
    /// Klassische Benefit-Liste mit Häkchen — exakt das bisherige Layout (Default).
    case benefitList
    /// Benefits als 2-Spalten-Karten-Grid mit SF-Symbol je Karte
    /// (Symbole aus `AppConfig.benefitIcons`, Fallback: Häkchen).
    case featureCards
    /// Großer Gradient-Header (Accent → AccentSecondary) mit App-Symbol + Tagline,
    /// Benefits kompakt darunter.
    case heroGradient
    /// Free-vs-Pro-Vergleichstabelle mit Häkchen/Strichen
    /// (Gratis-Zeilen aus `AppConfig.freeTierLabels`).
    case comparison
}
