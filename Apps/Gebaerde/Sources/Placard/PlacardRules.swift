import Foundation

// Werbung in Fingra (Gratisversion): genau EIN schmales Banner unten auf der Startseite (Lernpfad).
// Nie in einer Kamera-Übung, beim Buchstabieren, Lesen, Kalibrieren, im Onboarding, in der Paywall
// oder im Kauf. Diese Datei kennt weder SDK noch Oberfläche: reine Regeln, per Unit-Test prüfbar.

/// Status der iOS-Tracking-Erlaubnis (App-Tracking-Transparenz). Einzige Quelle für
/// personalisierte Werbung: es gibt keine eigene Vorfrage, nur eine Info-Karte mit „Weiter“,
/// die immer die System-Abfrage auslöst (Guideline 5.1.1(iv)).
enum TrackingState: Equatable {
    case undetermined
    case authorized
    case denied
    case restricted
}

/// Einrichtung aus der Info.plist: `FingraPlacard` (Anbieter), `FingraPlacardAppKey`, `FingraPlacardUnit`.
/// Anbieter „off“, leere Werte, unaufgelöste `$(…)` oder Platzhalter ergeben `nil`: die App bleibt werbefrei.
struct PlacardSetup: Equatable {
    let appKey: String
    let bannerUnit: String

    static let vendor = "levelplay"
    private static let unfilled = ["PLATZHALTER", "PLACEHOLDER", "TODO", "XXX", "CHANGEME"]

    init?(vendor: Any?, appKey: Any?, bannerUnit: Any?) {
        guard Self.scrub(vendor)?.lowercased() == Self.vendor,
              let key = Self.scrub(appKey),
              let unit = Self.scrub(bannerUnit) else { return nil }
        self.appKey = key
        self.bannerUnit = unit
    }

    init?(info: [String: Any]?) {
        self.init(vendor: info?["FingraPlacard"],
                  appKey: info?["FingraPlacardAppKey"],
                  bannerUnit: info?["FingraPlacardUnit"])
    }

    /// Getrimmter, eingetragener Wert oder `nil`.
    static func scrub(_ raw: Any?) -> String? {
        guard let text = (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, !text.hasPrefix("$(") else { return nil }
        let upper = text.uppercased()
        return unfilled.contains(where: { upper.contains($0) }) ? nil : text
    }
}

/// Startschalter der Automation. Werbung läuft in KEINEM Testlauf.
/// `-fingraAdSlot` zeigt im UI-Test einen Platzhalter am Bannerplatz (ohne SDK),
/// `-fingraProPreview` spielt im UI-Test die Pro-Version.
struct PlacardRun: Equatable {
    let automated: Bool
    let showsDummy: Bool
    let previewsPro: Bool

    init(arguments: [String], environment: [String: String]) {
        let auto = arguments.contains("-fingraUITest")
            || arguments.contains("-fingraScreenshots")
            || environment["XCTestConfigurationFilePath"] != nil
        automated = auto
        showsDummy = auto && arguments.contains("-fingraAdSlot") && !arguments.contains("-fingraScreenshots")
        previewsPro = auto && arguments.contains("-fingraProPreview")
    }
}

enum PlacardRules {
    /// Das SDK startet nur für geprüfte Gratisnutzer, nie in Testläufen, nur mit Einrichtung
    /// und erst, wenn die Info-Karte mit „Weiter“ bestätigt ist.
    static func maySpinUp(pro: Bool, ownershipChecked: Bool, automated: Bool,
                          setup: PlacardSetup?, informed: Bool) -> Bool {
        ownershipChecked && !pro && !automated && setup != nil && informed
    }

    /// Ob am Bannerplatz überhaupt etwas erscheint (Info-Karte, Banner oder Test-Platzhalter).
    static func holdsSpace(pro: Bool, ownershipChecked: Bool, automated: Bool,
                           servable: Bool, showsDummy: Bool) -> Bool {
        guard ownershipChecked, !pro else { return false }
        if showsDummy { return true }
        return servable && !automated
    }

    /// Personalisiert wird ausschließlich bei iOS-Erlaubnis (ATT .authorized).
    static func tailoredAllowed(_ tracking: TrackingState) -> Bool {
        tracking == .authorized
    }
}
