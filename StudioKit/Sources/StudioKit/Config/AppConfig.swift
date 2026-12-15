import SwiftUI

/// Zentrale Konfiguration einer App. Pro neuer App wird **nur diese Struktur** befüllt
/// (plus das app-spezifische `Features/`-Modul). Alles andere kommt aus StudioKit.
public struct AppConfig: Sendable {

    // MARK: Branding
    public let appName: String
    /// Kurzer Claim, z.B. in Onboarding/Paywall-Header.
    public let tagline: LocalizedStringResource
    /// Primär-/Akzentfarbe der App (Design-System leitet den Rest ab).
    public let accent: Color
    /// Optionale zweite Farbe für Verläufe (Paywall-Header, Share-Cards).
    public let accentSecondary: Color

    // MARK: Monetarisierung (StoreKit 2)
    /// App-Store-Produkt-IDs der Abos in Anzeige-Reihenfolge
    /// (z.B. `["….pro.monthly", "….pro.yearly"]`). Müssen exakt den in
    /// App Store Connect angelegten Abo-Produkten entsprechen.
    public let subscriptionProductIDs: [String]

    // MARK: Pflicht-Links (App Review 3.1.2)
    public let termsURL: URL
    public let privacyURL: URL
    public let supportEmail: String
    /// App Store ID (für „Rate"-Deeplink). Nach erstem App-Store-Connect-Eintrag eintragen.
    public let appStoreID: String?

    // MARK: Onboarding & Paywall-Inhalt
    public let onboardingPages: [OnboardingPage]
    /// Pro-Vorteile, die auf der Paywall gelistet werden.
    public let paywallBenefits: [LocalizedStringResource]

    // MARK: Paywall-Variante (Review-Risiko 4.3(b): Layout pro App variieren)
    /// Optische Paywall-Variante. Die 3.1.2-Pflicht-Elemente sind in ALLEN Varianten
    /// identisch prominent; nur Header/Benefit-Darstellung unterscheiden sich.
    public let paywallStyle: PaywallStyle
    /// SF-Symbole je Benefit, index-parallel zu `paywallBenefits` (nur `.featureCards`).
    /// Fehlende Einträge fallen auf `checkmark.circle.fill` zurück.
    public let benefitIcons: [String]
    /// Leistungen, die auch gratis enthalten sind (nur `.comparison`; Zeilen mit Häkchen
    /// in beiden Spalten). EN-Literal = Localizable-Key im App-Target, wie üblich.
    public let freeTierLabels: [String]
    /// Asset-Namen von Figuren/Bildern für den Paywall-Header (nur `.heroGradient`;
    /// leer = SF-Symbol wie bisher).
    public let paywallHeroImageAssets: [String]
    /// Rein visuelles Paywall-Angebot für Screenshot-Läufe: Der Simulator hat keine
    /// StoreKit-Verbindung, daher zeigt die Paywall in CI sonst nur den Fehler-Hinweis.
    /// Wird AUSSCHLIESSLICH mit Launch-Argument `-uiScreenshots` gerendert — im echten
    /// Betrieb kommen Titel/Preis/Dauer immer aus dem Store (3.1.2).
    public let screenshotOffering: [ScreenshotOffer]

    // MARK: Cross-Promo
    /// 2–3 thematisch passende Portfolio-Apps für die „Mehr von uns"-Sektion in den
    /// Einstellungen. Öffnet ein natives Store-Sheet in der App (SKStoreProductViewController).
    public let crossPromo: [CrossPromoApp]

    public init(
        appName: String,
        tagline: LocalizedStringResource,
        accent: Color,
        accentSecondary: Color,
        subscriptionProductIDs: [String],
        termsURL: URL,
        privacyURL: URL,
        supportEmail: String,
        appStoreID: String? = nil,
        onboardingPages: [OnboardingPage],
        paywallBenefits: [LocalizedStringResource],
        // Neue Parameter MIT Defaults — alle bestehenden Config-Initialisierungen
        // kompilieren unverändert weiter (abwärtskompatibel, additiv).
        paywallStyle: PaywallStyle = .benefitList,
        benefitIcons: [String] = [],
        freeTierLabels: [String] = [],
        paywallHeroImageAssets: [String] = [],
        screenshotOffering: [ScreenshotOffer] = [],
        crossPromo: [CrossPromoApp] = []
    ) {
        self.appName = appName
        self.tagline = tagline
        self.accent = accent
        self.accentSecondary = accentSecondary
        self.subscriptionProductIDs = subscriptionProductIDs
        self.termsURL = termsURL
        self.privacyURL = privacyURL
        self.supportEmail = supportEmail
        self.appStoreID = appStoreID
        self.onboardingPages = onboardingPages
        self.paywallBenefits = paywallBenefits
        self.paywallStyle = paywallStyle
        self.benefitIcons = benefitIcons
        self.freeTierLabels = freeTierLabels
        self.paywallHeroImageAssets = paywallHeroImageAssets
        self.screenshotOffering = screenshotOffering
        self.crossPromo = crossPromo
    }
}

// MARK: - Environment-Zugriff

private struct AppConfigKey: EnvironmentKey {
    // Sinnvoller Fallback, damit Previews ohne explizite Config laufen.
    static let defaultValue = AppConfig.preview
}

public extension EnvironmentValues {
    var appConfig: AppConfig {
        get { self[AppConfigKey.self] }
        set { self[AppConfigKey.self] = newValue }
    }
}

public extension View {
    /// Stellt die `AppConfig` der gesamten View-Hierarchie zur Verfügung.
    func appConfig(_ config: AppConfig) -> some View {
        environment(\.appConfig, config)
    }
}

public extension AppConfig {
    /// Dummy-Config für SwiftUI-Previews.
    static let preview = AppConfig(
        appName: "Preview",
        tagline: "Tagline preview",
        accent: .blue,
        accentSecondary: .purple,
        subscriptionProductIDs: [],
        termsURL: URL(string: "https://example.com/terms")!,
        privacyURL: URL(string: "https://example.com/privacy")!,
        supportEmail: "support@example.com",
        onboardingPages: OnboardingPage.previewPages,
        paywallBenefits: ["Benefit one", "Benefit two", "Benefit three"]
    )
}
