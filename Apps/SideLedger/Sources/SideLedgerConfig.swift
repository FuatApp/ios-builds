import SwiftUI
import StudioKit

extension AppConfig {
    /// Konfiguration der App „SideLedger". Nur diese Datei + `Features/` ist app-spezifisch.
    /// Die `LocalizedStringResource`-Literale sind zugleich die EN-Texte; die DE-Übersetzungen
    /// liegen in `de.lproj/Localizable.strings` (Key = englischer Satz).
    static let sideLedger = AppConfig(
        appName: "SideLedger",
        tagline: "Know what's yours. Set the rest aside.",
        accent: Color(red: 0.10, green: 0.42, blue: 0.34),        // seriöses Tannengrün
        accentSecondary: Color(red: 0.76, green: 0.60, blue: 0.20), // gedämpftes Gold
        // Müssen exakt den Abo-Produkten in App Store Connect entsprechen (siehe SETUP.md).
        subscriptionProductIDs: [
            "de.appsjedewoche.sideledger.pro.monthly",
            "de.appsjedewoche.sideledger.pro.yearly"
        ],
        termsURL: URL(string: "https://fuatapp.github.io/appsjedewoche-legal/sideledger/terms.html")!,
        privacyURL: URL(string: "https://fuatapp.github.io/appsjedewoche-legal/sideledger/privacy.html")!,
        supportEmail: "info@saracai.de",
        appStoreID: "6787978267",
        onboardingPages: [
            .init(systemImage: "eurosign.circle.fill",
                  title: "Log what you earn.",
                  subtitle: "Add each payment in seconds — amount, date, done."),
            .init(systemImage: "chart.pie.fill",
                  title: "See what's really yours.",
                  subtitle: "SideLedger estimates how much to set aside for taxes — so the tax bill never surprises you."),
            .init(systemImage: "square.and.arrow.up.fill",
                  title: "Share a clean report.",
                  subtitle: "Export a tidy set-aside report for yourself or your tax advisor. Estimates only — not tax advice.")
        ],
        paywallBenefits: [
            "Unlimited income entries",
            // Ab 1.1: Gratisversion zeigt ein Banner. Pflicht: „werbefrei" unter den ersten 3 Vorteilen.
            "No ads, not even a small banner",
            "Full-year tax projection",
            "PDF report for your tax advisor",
            "All report card designs"
        ],
        // Paywall-Variante (4.3(b): Layout studioweit variieren, nicht pixel-identisch).
        paywallStyle: .comparison,
        // Gratis-Zeilen der Free-vs-Pro-Tabelle (EN-Literal = Localizable-Key).
        freeTierLabels: [
            "Income logging with set-aside estimate",
            "Income figures stay on your device"
        ],
        // Anzeige-Angebot für Screenshot-CI (Preise = ASC; yearly zuletzt → vorausgewählt).
        // Nur unter -uiScreenshots sichtbar — liefert den Abo-Review-Screenshot (2.1(b)).
        screenshotOffering: [
            ScreenshotOffer(id: "monthly", name: "Monthly", period: "1 month",
                            price: "4,99 €", intro: "7 days free"),
            ScreenshotOffer(id: "yearly", name: "Yearly", period: "1 year",
                            price: "29,99 €", intro: "7 days free")
        ]
    )
}
