import SwiftUI
import StudioKit

extension AppConfig {
    /// Konfiguration der App „Doughy" (Sauerteig-Starter als Tamagotchi). Nur diese Datei +
    /// `Features/` ist app-spezifisch. Die `LocalizedStringResource`-Literale sind zugleich
    /// die EN-Texte; die DE-Übersetzungen liegen in `de.lproj/Localizable.strings`
    /// (Key = englischer Satz).
    static let doughy = AppConfig(
        appName: "Doughy",
        tagline: "Your sourdough starter, alive and happy.",
        accent: Color(red: 0.72, green: 0.45, blue: 0.20),          // gebackene Kruste
        accentSecondary: Color(red: 0.95, green: 0.78, blue: 0.36), // warmes Krumen-Gelb
        // Müssen exakt den Abo-Produkten in App Store Connect entsprechen (siehe SETUP.md).
        subscriptionProductIDs: [
            "de.appsjedewoche.doughy.pro.monthly",
            "de.appsjedewoche.doughy.pro.yearly"
        ],
        termsURL: URL(string: "https://fuatapp.github.io/appsjedewoche-legal/doughy/terms.html")!,
        privacyURL: URL(string: "https://fuatapp.github.io/appsjedewoche-legal/doughy/privacy.html")!,
        supportEmail: "info@saracai.de",
        appStoreID: "6800427853",
        onboardingPages: [
            .init(systemImage: "face.smiling",
                  title: "Your starter is alive.",
                  subtitle: "Doughy turns your sourdough starter into a little companion with a face — bubbly when fed, grumpy when hungry. Your starters and bakes stay on your iPhone."),
            .init(systemImage: "bell.badge.fill",
                  title: "Never forget a feeding.",
                  subtitle: "Doughy reminds you before your starter gets hungry — tuned to counter or fridge, and never in the middle of the night."),
            .init(systemImage: "birthday.cake.fill",
                  title: "Celebrate birthdays & bake bread.",
                  subtitle: "Log feedings and bakes, watch milestones roll in, and share your starter's big days with friends.")
        ],
        // Nur Features versprechen, die es wirklich gibt (App Review 2.3.1).
        // Ab 1.1 hat die Gratisversion einen Werbestreifen: „werbefrei" gehört unter die ersten drei.
        paywallBenefits: [
            "Unlimited starters",
            "Completely ad-free",
            "Unlimited bake journal",
            "All share card designs",
            "Jar outfits & accessories",
            "Advanced dough calculator presets"
        ],
        // Paywall-Variante (4.3(b)): heroGradient steckt in 2 Apps, die gerade in Review
        // sind — comparison rotiert und zeigt ehrlich, was gratis bleibt (3.1.1-Stärke).
        paywallStyle: .comparison,
        freeTierLabels: [
            "One starter with feedings & reminders",
            "Bake journal (up to 10 bakes)",
            "Dough calculator",
            "Full JSON backup"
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
        // „Mehr von uns" in den Einstellungen (thematisch passende Portfolio-Apps).
        crossPromo: [
            CrossPromoApp(id: "6790003543",
                          name: "Hive Log — Beekeeping",
                          tagline: "Inspections, treatments, harvest",
                          symbol: "leaf"),
            CrossPromoApp(id: "6788362643",
                          name: "Fangbuch — Catch Log",
                          tagline: "Your catch log, club report as PDF",
                          symbol: "fish.fill"),
            CrossPromoApp(id: "6787766630",
                          name: "Shelf: Reading Tracker",
                          tagline: "Reading log, TBR & stats",
                          symbol: "book.fill")
        ]
    )
}
