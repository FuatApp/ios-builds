import Foundation

/// Ein rein visueller Paywall-Eintrag für Screenshot-Läufe (`AppConfig.screenshotOffering`).
/// Texte folgen der Studio-Konvention: `LocalizedStringResource`-Literal = EN-Text,
/// DE-Übersetzung im App-Target (Key = englischer Satz). Preise als fertiger String
/// (z. B. "3,99 €"), da ohne Store-Verbindung keine Formatierung verfügbar ist.
public struct ScreenshotOffer: Identifiable, Sendable {
    public let id: String
    public let name: LocalizedStringResource
    public let period: LocalizedStringResource
    public let price: String
    /// Trial-Zeile (z. B. "7 days free"); `nil` = kein Einführungsangebot zeigen.
    public let intro: LocalizedStringResource?
    /// Preis je Sprachcode (z. B. ["de": "3,99 €"]). Ohne Treffer gilt `price`.
    /// Grund: Die Screenshot-CI lief auf US-Storefront-Optik — deutsche Store-Screenshots
    /// zeigten $-Preise. So zeigt der DE-Lauf €, der EN-Lauf $.
    public let localizedPrices: [String: String]

    public init(id: String,
                name: LocalizedStringResource,
                period: LocalizedStringResource,
                price: String,
                intro: LocalizedStringResource? = nil,
                localizedPrices: [String: String] = [:]) {
        self.id = id
        self.name = name
        self.period = period
        self.price = price
        self.intro = intro
        self.localizedPrices = localizedPrices
    }

    /// Preis für die aktive Sprache (Fallback: `price`).
    public var displayPrice: String {
        let lang = Locale.current.language.languageCode?.identifier ?? "en"
        return localizedPrices[lang] ?? price
    }
}
