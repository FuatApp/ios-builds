import SwiftUI
import StudioKit

extension AppConfig {
    /// Konfiguration der App Belegtresor / Warranty Vault. Alle sichtbaren Texte sind
    /// Localizable-Keys (DE+EN im App-Target); `LocalizedStringResource` löst sie im
    /// Main-Bundle auf.
    static let belegtresor = AppConfig(
        appName: "Belegtresor",                     // im EN-Store Warranty Vault (nur ASO/InfoPlist)
        tagline: "config.tagline",
        accent: Color(red: 0.15, green: 0.38, blue: 0.72),        // tiefes Tresor-Blau
        accentSecondary: Color(red: 0.85, green: 0.65, blue: 0.25), // Messing-Gold
        // Müssen exakt den Abo-Produkten in App Store Connect entsprechen (siehe SETUP.md).
        subscriptionProductIDs: [
            "de.appsjedewoche.belegtresor.pro.monthly",
            "de.appsjedewoche.belegtresor.pro.yearly"
        ],
        termsURL: URL(string: "https://fuatapp.github.io/appsjedewoche-legal/belegtresor/terms.html")!,
        privacyURL: URL(string: "https://fuatapp.github.io/appsjedewoche-legal/belegtresor/privacy.html")!,
        supportEmail: "info@saracai.de",
        appStoreID: "6788009899",
        onboardingPages: [
            .init(systemImage: "shield.checkered",
                  title: "onboarding.1.title",
                  subtitle: "onboarding.1.subtitle"),
            .init(systemImage: "bell.badge.fill",
                  title: "onboarding.2.title",
                  subtitle: "onboarding.2.subtitle"),
            .init(systemImage: "doc.richtext.fill",
                  title: "onboarding.3.title",
                  subtitle: "onboarding.3.subtitle")
        ],
        // Nur Features versprechen, die es wirklich gibt (App Review 2.3.1).
        // „Werbefrei“ muss unter den ersten drei stehen (Gratisversion zeigt ab 1.2 ein Banner).
        paywallBenefits: [
            "paywall.benefit.unlimited",
            "paywall.benefit.adfree",
            "paywall.benefit.photos",
            "paywall.benefit.pdf",
            "paywall.benefit.stats"
        ],
        // Paywall-Variante (4.3(b): Layout studioweit variieren, nicht pixel-identisch).
        paywallStyle: .heroGradient,
        // Anzeige-Angebot für Screenshot-CI (Preise = ASC; yearly zuletzt → vorausgewählt).
        // Nur unter -uiScreenshots sichtbar — liefert den Abo-Review-Screenshot (2.1(b)).
        screenshotOffering: [
            ScreenshotOffer(id: "monthly", name: "Monthly", period: "1 month",
                            price: "3,99 €", intro: "7 days free",
                            localizedPrices: ["de": "3,99 €"]),
            ScreenshotOffer(id: "yearly", name: "Yearly", period: "1 year",
                            price: "24,99 €", intro: "7 days free",
                            localizedPrices: ["de": "24,99 €"])
        ],
        // „Mehr von uns" in den Einstellungen (2–3 thematisch passende Portfolio-Apps).
        crossPromo: [
            CrossPromoApp(id: "6792398295",
                          name: "Nebenkosten-Check für Mieter",
                          tagline: "Check your utility bill for errors",
                          symbol: "checkmark.seal"),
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
