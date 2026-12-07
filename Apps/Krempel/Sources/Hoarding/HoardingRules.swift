import Foundation

// Werbung in Krempel (nur Gratisversion). Diese Datei kennt weder SDK noch Oberfläche:
// reine Regeln, per Unit-Test prüfbar (Tests/AppHoardingTests.swift).
//  - Banner nur auf Start und Sammelbuch.
//  - Vollbild (Interstitial) nur auf dem Laufende-Screen, höchstens jeder 2. Lauf, frühestens 3 min
//    nach dem letzten; nie beim App-Start, nie mitten im Markttag.
//  - Belohnungsvideo freiwillig: „Kisten nachfüllen“, einmal pro Markttag.
//  - Vor dem SDK-Start ein neutraler Hinweis am Bannerplatz mit EINEM Knopf „Weiter“ (keine eigene
//    Ja/Nein-Frage, Guideline 5.1.1(iv)); danach immer die iOS-Abfrage (ATT). Personalisiert nur bei
//    ATT .authorized, sonst allgemeine Anzeigen ohne Werbe-ID.

/// Stand der iOS-Tracking-Erlaubnis (Spiegel von `ATTrackingManager.AuthorizationStatus`).
enum TrackingState: String, Equatable {
    case notDetermined, authorized, denied, restricted
}

/// Orte in der App. Nur zwei davon tragen ein Banner, nur einer ein Vollbild.
enum HoardingSpot: String, CaseIterable, Equatable {
    case start, merchants, shop, unpack, stall, market, evening, runEnd, book, paywall, settings

    var carriesBanner: Bool { self == .start || self == .book }
    var carriesInterstitial: Bool { self == .runEnd }
}

/// Einrichtung aus der Info.plist (`KrempelStall*`). Anbieter „off“, leere Werte, unaufgelöste `$(…)`
/// oder Platzhalter ergeben `nil`: die App bleibt werbefrei. Interstitial/Rewarded sind optional.
struct HoardingSetup: Equatable {
    let appKey: String
    let bannerUnit: String
    let interstitialUnit: String?
    let rewardedUnit: String?

    static let vendor = "levelplay"
    private static let unfilled = ["PLATZHALTER", "PLACEHOLDER", "TODO", "XXX", "CHANGEME"]

    init?(vendor: Any?, appKey: Any?, bannerUnit: Any?, interstitialUnit: Any?, rewardedUnit: Any?) {
        guard Self.scrub(vendor)?.lowercased() == Self.vendor,
              let key = Self.scrub(appKey),
              let banner = Self.scrub(bannerUnit) else { return nil }
        self.appKey = key
        self.bannerUnit = banner
        self.interstitialUnit = Self.scrub(interstitialUnit)
        self.rewardedUnit = Self.scrub(rewardedUnit)
    }

    init?(info: [String: Any]?) {
        self.init(vendor: info?["KrempelStall"],
                  appKey: info?["KrempelStallAppKey"],
                  bannerUnit: info?["KrempelStallBannerUnit"],
                  interstitialUnit: info?["KrempelStallInterstitialUnit"],
                  rewardedUnit: info?["KrempelStallRewardedUnit"])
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
/// `-krempelAdSlot` zeigt im UI-Test einen Platzhalter am Bannerplatz (ohne SDK),
/// `-krempelProPreview` spielt im UI-Test die Pro-Version.
struct HoardingRun: Equatable {
    let automated: Bool
    let showsDummy: Bool
    let previewsPro: Bool

    init(arguments: [String], environment: [String: String]) {
        let auto = arguments.contains("-krempelUITest")
            || arguments.contains("-krempelScreenshots")
            || environment["XCTestConfigurationFilePath"] != nil
        automated = auto
        showsDummy = auto && arguments.contains("-krempelAdSlot") && !arguments.contains("-krempelScreenshots")
        previewsPro = auto && arguments.contains("-krempelProPreview")
    }
}

/// Was der Knopf „Kisten nachfüllen“ gerade anbietet.
enum RefillOffer: Equatable {
    /// Kein Knopf (schon genutzt, nicht im Einkauf, oder kein Video verfügbar).
    case none
    /// Pro: einmal pro Tag ohne Werbung.
    case free
    /// Gratis: nach einem freiwilligen Video.
    case video
}

enum HoardingRules {
    /// Mindestabstand zwischen zwei Vollbild-Anzeigen.
    static let interstitialGap: TimeInterval = 180
    /// Vollbild höchstens nach jedem n-ten beendeten Lauf.
    static let runsPerInterstitial = 2

    /// Das SDK startet nur für geprüfte Gratisnutzer, nie in Testläufen, nur mit Einrichtung
    /// und erst, wenn der Hinweis mit „Weiter“ bestätigt ist.
    static func maySpinUp(pro: Bool, ownershipChecked: Bool, automated: Bool,
                          setup: HoardingSetup?, acknowledged: Bool) -> Bool {
        ownershipChecked && !pro && !automated && setup != nil && acknowledged
    }

    /// Ob am Bannerplatz überhaupt etwas erscheint (Hinweis, Banner oder Test-Platzhalter).
    static func holdsSpace(pro: Bool, ownershipChecked: Bool, automated: Bool,
                           servable: Bool, showsDummy: Bool) -> Bool {
        guard ownershipChecked, !pro else { return false }
        if showsDummy { return true }
        return servable && !automated
    }

    /// Ein Ort zeigt den Bannerplatz nur, wenn er Banner tragen darf und überhaupt Platz gehalten wird.
    static func bannerVisible(at spot: HoardingSpot, holdsSpace: Bool) -> Bool {
        spot.carriesBanner && holdsSpace
    }

    /// Personalisiert wird allein nach der iOS-Erlaubnis (ATT .authorized).
    static func tailoredAllowed(tracking: TrackingState) -> Bool {
        tracking == .authorized
    }

    /// Nach „Weiter“ kommt immer die iOS-Tracking-Abfrage, sofern noch offen; nie in Tests, nie für Pro,
    /// nie ohne Werbe-Einrichtung.
    static func asksTracking(tracking: TrackingState, automated: Bool, pro: Bool, configured: Bool) -> Bool {
        tracking == .notDetermined && !automated && !pro && configured
    }

    /// Vollbild-Takt: nur am Laufende, ab dem 2. beendeten Lauf seit dem letzten Vollbild,
    /// frühestens 3 min nach dem letzten.
    static func interstitialDue(spot: HoardingSpot, pro: Bool, runsSinceLast: Int,
                                lastShown: Date?, now: Date) -> Bool {
        guard spot.carriesInterstitial, !pro, runsSinceLast >= runsPerInterstitial else { return false }
        guard let lastShown else { return true }
        return now.timeIntervalSince(lastShown) >= interstitialGap
    }

    /// „Kisten nachfüllen“: einmal pro Markttag, nur im Einkauf. Pro ohne Video, Gratis nur mit
    /// bereitem Video.
    static func refillOffer(pro: Bool, shopping: Bool, rerollUsed: Bool, videoReady: Bool) -> RefillOffer {
        guard shopping, !rerollUsed else { return .none }
        if pro { return .free }
        return videoReady ? .video : .none
    }
}

/// Zähler für den Vollbild-Takt (überlebt Neustarts der App).
struct InterstitialLedger: Equatable {
    var runsSinceLast: Int
    var lastShown: Date?

    static let runsKey = "krempel.hoarding.runsSinceLast"
    static let lastKey = "krempel.hoarding.lastShown"

    init(runsSinceLast: Int = 0, lastShown: Date? = nil) {
        self.runsSinceLast = runsSinceLast
        self.lastShown = lastShown
    }

    init(store: UserDefaults) {
        runsSinceLast = store.integer(forKey: Self.runsKey)
        lastShown = store.object(forKey: Self.lastKey) as? Date
    }

    func save(to store: UserDefaults) {
        store.set(runsSinceLast, forKey: Self.runsKey)
        if let lastShown { store.set(lastShown, forKey: Self.lastKey) } else { store.removeObject(forKey: Self.lastKey) }
    }

    mutating func runEnded() { runsSinceLast += 1 }

    mutating func shown(at date: Date) {
        runsSinceLast = 0
        lastShown = date
    }
}
