import SwiftUI
import StudioKit

extension AppConfig {
    /// Konfiguration der App „Nebenkosten-Check" (App #21). Nur diese Datei +
    /// `Features/` ist app-spezifisch. Alle Texte sind Lokalisierungs-Keys →
    /// DE/EN aus `Localizable.strings` (DE ist der Zielmarkt — deutsches Mietrecht;
    /// EN ehrlich als Tool für Mieter in Deutschland).
    static let nebenkostenCheck = AppConfig(
        appName: "Nebenkosten-Check",
        tagline: "config.tagline",
        accent: Color(red: 0.18, green: 0.37, blue: 0.55),          // Vertrauens-Blau
        accentSecondary: Color(red: 0.25, green: 0.64, blue: 0.42), // Prüf-Haken-Grün
        // Müssen exakt den Abo-Produkten in App Store Connect entsprechen (SETUP.md).
        subscriptionProductIDs: [
            "de.appsjedewoche.nebenkostencheck.pro.monthly",
            "de.appsjedewoche.nebenkostencheck.pro.yearly"
        ],
        termsURL: URL(string: "https://fuatapp.github.io/appsjedewoche-legal/nebenkostencheck/terms.html")!,
        privacyURL: URL(string: "https://fuatapp.github.io/appsjedewoche-legal/nebenkostencheck/privacy.html")!,
        supportEmail: "info@saracai.de",
        // appStoreID: nach dem ersten ASC-Eintrag nachtragen (Rate-Deeplink).
        appStoreID: nil,
        onboardingPages: [
            .init(systemImage: "doc.text.magnifyingglass",
                  title: "onboarding.page1.title",
                  subtitle: "onboarding.page1.subtitle"),
            .init(systemImage: "list.bullet.rectangle",
                  title: "onboarding.page2.title",
                  subtitle: "onboarding.page2.subtitle"),
            .init(systemImage: "eurosign.circle",
                  title: "onboarding.page3.title",
                  subtitle: "onboarding.page3.subtitle"),
            .init(systemImage: "lock.shield",
                  title: "onboarding.page4.title",
                  subtitle: "onboarding.page4.subtitle")
        ],
        // Nur Features versprechen, die es wirklich gibt (App Review 2.3.1).
        paywallBenefits: PaywallVorteile.schluessel.map { LocalizedStringResource(stringLiteral: $0) },
        // Paywall-Variante (4.3(b): Layout studioweit variieren, nicht pixel-identisch).
        paywallStyle: .comparison,
        // Gratis-Zeilen der Free-vs-Pro-Tabelle — nur, was Free WIRKLICH kann:
        // 1 Abrechnung, Formal-Check + Fristen, kompletter Erklär-Katalog.
        freeTierLabels: [
            "paywall.free.abrechnung",
            "paywall.free.formal",
            "paywall.free.fristen",
            "paywall.free.katalog"
        ],
        // Anzeige-Angebot für Screenshot-CI (Preise = ASC; yearly zuletzt → vorausgewählt).
        // Nur unter -uiScreenshots sichtbar — liefert den Abo-Review-Screenshot (2.1(b)).
        screenshotOffering: [
            ScreenshotOffer(id: "monthly", name: "Monthly", period: "1 month",
                            price: "4,99 €",
                            localizedPrices: ["de": "4,99 €"]),
            ScreenshotOffer(id: "yearly", name: "Yearly", period: "1 year",
                            price: "29,99 €", intro: "7 days free",
                            localizedPrices: ["de": "29,99 €"])
        ],
        // „Mehr von uns": thematisch passende Finanz-/Alltags-Apps des Portfolios.
        crossPromo: [
            CrossPromoApp(id: "6788009899",
                          name: "Warranty Vault",
                          tagline: "Receipts & warranty deadlines",
                          symbol: "doc.text.magnifyingglass"),
            CrossPromoApp(id: "6787978267",
                          name: "SideLedger: Tax Set-Aside",
                          tagline: "Know what to set aside for tax",
                          symbol: "percent"),
            CrossPromoApp(id: "6789999957",
                          name: "DeductDrive: Mileage Log",
                          tagline: "Trips logged, deductions ready",
                          symbol: "car")
        ]
    )
}

/// Pro-Vorteile der Paywall als Lokalisierungs-Schlüssel (per Unit-Test geprüft).
/// Ab 1.2 zeigt die Gratisversion ein Banner: „werbefrei“ muss unter den ersten drei stehen.
enum PaywallVorteile {
    static let schluessel = [
        "paywall.benefit.ampel",
        "paywall.benefit.werbefrei",
        "paywall.benefit.para35a",
        "paywall.benefit.pdf",
        "paywall.benefit.mehrere"
    ]
}
