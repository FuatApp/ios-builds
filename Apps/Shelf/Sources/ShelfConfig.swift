import SwiftUI
import StudioKit

extension AppConfig {
    /// Konfiguration der App „Shelf". Nur diese Datei + `Features/` ist app-spezifisch.
    static let shelf = AppConfig(
        appName: "Shelf",
        tagline: "Track every book. Show off your year.",
        accent: Color(red: 0.83, green: 0.45, blue: 0.27),       // warmes Terrakotta
        accentSecondary: Color(red: 0.45, green: 0.35, blue: 0.62),
        // Müssen exakt den Abo-Produkten in App Store Connect entsprechen (siehe SETUP.md).
        subscriptionProductIDs: [
            "de.appsjedewoche.shelf.pro.monthly",
            "de.appsjedewoche.shelf.pro.yearly"
        ],
        termsURL: URL(string: "https://fuatapp.github.io/appsjedewoche-legal/shelf/terms.html")!,
        privacyURL: URL(string: "https://fuatapp.github.io/appsjedewoche-legal/shelf/privacy.html")!,
        supportEmail: "info@saracai.de",
        appStoreID: "6787766630",
        onboardingPages: [
            .init(systemImage: "books.vertical.fill",
                  title: "Track every book you read.",
                  subtitle: "Scan a barcode to add a book in one tap. Log pages and minutes as you go."),
            .init(systemImage: "flame.fill",
                  title: "Build a reading streak.",
                  subtitle: "A gentle daily streak keeps you turning pages — without the pressure."),
            .init(systemImage: "square.and.arrow.up.fill",
                  title: "Show off your year in books.",
                  subtitle: "Generate a beautiful, shareable card of your reading stats.")
        ],
        // Nur Features versprechen, die es wirklich gibt (App Review 2.3.1).
        // Ab 1.1 zeigt die Gratisversion ein Banner: „werbefrei“ steht deshalb ganz vorn.
        paywallBenefits: [
            "Read without ads: Pro has none",
            "Unlimited shareable card styles & themes",
            "Detailed stats: minutes, active days & pace",
            "Every future Pro feature included"
        ],
        // Paywall-Variante (4.3(b): Layout studioweit variieren, nicht pixel-identisch).
        paywallStyle: .featureCards,
        // Index-parallel zu paywallBenefits.
        benefitIcons: [
            "nosign",
            "paintpalette.fill",
            "chart.bar.fill",
            "sparkles"
        ],
        // Anzeige-Angebot für Screenshot-CI (Preise = ASC; yearly zuletzt → vorausgewählt).
        // Nur unter -uiScreenshots sichtbar — liefert den Abo-Review-Screenshot (2.1(b)).
        screenshotOffering: [
            ScreenshotOffer(id: "monthly", name: "Monthly", period: "1 month",
                            price: "3,99 €", intro: "7 days free"),
            ScreenshotOffer(id: "yearly", name: "Yearly", period: "1 year",
                            price: "24,99 €", intro: "7 days free")
        ]
    )
}
