import SwiftUI
import StudioKit

extension AppConfig {
    /// Konfiguration der App „Fangbuch". Nur diese Datei + `Features/` ist app-spezifisch.
    /// Die `LocalizedStringResource`-Literale sind zugleich die EN-Texte; die
    /// DE-Übersetzungen liegen in `de.lproj/Localizable.strings` (Key = englischer Satz).
    static let fangbuch = AppConfig(
        appName: "Fangbuch",
        tagline: "Your catches. Your device. Your club report.",
        accent: Color(red: 0.10, green: 0.36, blue: 0.55),          // tiefes See-Blau
        accentSecondary: Color(red: 0.38, green: 0.65, blue: 0.38), // Ufer-Grün
        // Müssen exakt den Abo-Produkten in App Store Connect entsprechen (siehe SETUP.md).
        subscriptionProductIDs: [
            "de.appsjedewoche.fangbuch.pro.monthly",
            "de.appsjedewoche.fangbuch.pro.yearly"
        ],
        termsURL: URL(string: "https://fuatapp.github.io/appsjedewoche-legal/fangbuch/terms.html")!,
        privacyURL: URL(string: "https://fuatapp.github.io/appsjedewoche-legal/fangbuch/privacy.html")!,
        supportEmail: "info@saracai.de",
        appStoreID: "6788362643",
        onboardingPages: [
            .init(systemImage: "fish.fill",
                  title: "Your catch log. No cloud, no account.",
                  subtitle: "Log every catch in 30 seconds — species, size, bait, photo. Your log stays on your iPhone."),
            .init(systemImage: "chart.bar.fill",
                  title: "Know what bites where.",
                  subtitle: "Species, best months, best baits — statistics built from your own catches."),
            // §9: Onboarding-Fußnote Seite 3 ist Teil des Subtitles (OnboardingPage hat
            // bewusst kein eigenes Fußnoten-Feld).
            .init(systemImage: "doc.text.fill",
                  title: "The catch list your club asks for.",
                  subtitle: "Export your annual catch report as a clean PDF — date, water, species, count, size. Fangbuch keeps your records — your permit rules remain authoritative.")
        ],
        // Nur Features versprechen, die es wirklich gibt (App Review 2.3.1).
        paywallBenefits: [
            "Unlimited catches per year",
            // Werbefrei steht bewusst unter den ersten drei Vorteilen (Gratisversion zeigt ab 1.2 ein Banner).
            "Ad-free: no banner under your catches",
            "Club catch list as PDF (annual report)",
            "A photo with every catch",
            "Multi-year statistics, patterns & personal bests",
            "CSV export of your catch log"
        ],
        // Paywall-Variante (4.3(b): Layout studioweit variieren, nicht pixel-identisch).
        paywallStyle: .featureCards,
        // Index-parallel zu paywallBenefits.
        benefitIcons: [
            "fish.fill",
            "nosign",
            "doc.text.fill",
            "camera.fill",
            "chart.bar.xaxis",
            "tablecells"
        ],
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
            CrossPromoApp(id: "6790003543",
                          name: "Hive Log — Beekeeping",
                          tagline: "Inspections, treatments, harvest",
                          symbol: "leaf"),
            CrossPromoApp(id: "6788009899",
                          name: "Warranty Vault",
                          tagline: "Receipts for your gear, warranties kept",
                          symbol: "doc.text.magnifyingglass"),
            CrossPromoApp(id: "6787766630",
                          name: "Shelf: Reading Tracker",
                          tagline: "Reading log, TBR & stats",
                          symbol: "books.vertical")
        ]
    )
}
