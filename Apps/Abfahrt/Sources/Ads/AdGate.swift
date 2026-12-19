import Foundation

// Reine Entscheidungslogik für Werbung — ohne SDK-Import, damit sie vollständig testbar ist.
// Harte Regeln:
//  - Pro (jeder Kauf), UI-Tests/Screenshots, Anbieter „none"/fehlend oder fehlende IDs → SDK wird NIE gestartet.
//  - Gratis-Version: zuerst die iOS-Tracking-Abfrage (ATT); ohne iOS-Antwort kein SDK (ab 1.1).
//  - EWR/UK/CH oder unbekannte Region → danach eigene Einwilligungsabfrage, vorher keine Werbung.
//  - Interstitial höchstens 1× pro 3 Minuten und nur nach „Parkplatz gesichert" / „Fahrt beendet".

/// Antwort auf die eigene Werbe-Abfrage (bzw. der Schalter in den Einstellungen).
enum AdConsent: String, Equatable {
    case personalized
    case nonPersonalized
}

/// Ob vor der ersten Werbung eine Einwilligung eingeholt werden muss.
enum AdRegion: Equatable {
    /// EWR, Vereinigtes Königreich, Schweiz — oder Region nicht bestimmbar.
    case consentRequired
    case noConsentRequired

    /// EU-27 + Island, Liechtenstein, Norwegen (EWR) + UK + Schweiz, ISO 3166-1 alpha-2.
    static let consentCountriesAlpha2: Set<String> = [
        "AT", "BE", "BG", "HR", "CY", "CZ", "DK", "EE", "FI", "FR", "DE", "GR", "HU", "IE",
        "IT", "LV", "LT", "LU", "MT", "NL", "PL", "PT", "RO", "SK", "SI", "ES", "SE",
        "IS", "LI", "NO",
        "GB", "UK",
        "CH",
    ]

    /// Dieselben Länder als alpha-3 (StoreKit `Storefront.countryCode`).
    static let consentCountriesAlpha3: Set<String> = [
        "AUT", "BEL", "BGR", "HRV", "CYP", "CZE", "DNK", "EST", "FIN", "FRA", "DEU", "GRC", "HUN", "IRL",
        "ITA", "LVA", "LTU", "LUX", "MLT", "NLD", "POL", "PRT", "ROU", "SVK", "SVN", "ESP", "SWE",
        "ISL", "LIE", "NOR",
        "GBR",
        "CHE",
    ]

    /// Storefront (alpha-3) und Geräteregion (alpha-2). Zeigt EINE Quelle auf ein Einwilligungsland,
    /// gilt die Einwilligungspflicht. Sind beide unbrauchbar → unbekannt → Einwilligungspflicht.
    static func classify(storefrontAlpha3: String?, localeAlpha2: String?) -> AdRegion {
        let storefront = normalized(storefrontAlpha3, length: 3)
        let locale = normalized(localeAlpha2, length: 2)
        if storefront == nil && locale == nil { return .consentRequired }
        if let storefront, consentCountriesAlpha3.contains(storefront) { return .consentRequired }
        if let locale, consentCountriesAlpha2.contains(locale) { return .consentRequired }
        return .noConsentRequired
    }

    /// Nur echte Ländercodes aus Buchstaben (kein „001" = Welt, kein „ZZ"/„ZZZ" = unbekannt).
    private static func normalized(_ raw: String?, length: Int) -> String? {
        guard let raw else { return nil }
        let code = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard code.count == length,
              code.unicodeScalars.allSatisfy({ CharacterSet.uppercaseLetters.contains($0) && $0.isASCII }),
              code != String(repeating: "Z", count: length) else { return nil }
        return code
    }
}

enum AdOffReason: Equatable {
    case pro
    case automation
    case noAppID
}

/// Werbe-Anbieter, gewählt per Info.plist `AbfahrtAdProvider` (wie Spalte `anbieter` der Android-
/// Playstore-Maschine). Pro Build ist genau EIN SDK aktiv; „none" = Werbung aus.
enum AdProviderKind: String, Equatable, CaseIterable {
    case levelplay
    case startio
    case none

    /// Name, der in Einwilligung/Einstellungen genannt wird.
    var partnerName: String {
        switch self {
        case .levelplay: return "Unity LevelPlay"
        case .startio: return "Start.io"
        case .none: return ""
        }
    }
}

/// Aufgelöste Werbe-Konfiguration. Existiert nur, wenn Anbieter gewählt, im Build einkompiliert
/// und mit allen nötigen IDs versehen ist — sonst gibt es keine Konfiguration und damit kein SDK.
struct AdConfig: Equatable {
    let provider: AdProviderKind
    /// Start.io: App-ID. LevelPlay: App-Key.
    let appKey: String
    /// Nur LevelPlay: Ad-Unit-IDs; nil = Format aus. Start.io braucht keine Units.
    let bannerUnit: String?
    let interstitialUnit: String?

    var hasBanner: Bool { provider == .startio || bannerUnit != nil }
    var hasInterstitial: Bool { provider == .startio || interstitialUnit != nil }
}

enum AdDecision: Equatable {
    /// SDK darf nicht gestartet werden, keine Werbeflächen.
    case off(AdOffReason)
    /// Erst eigene Abfrage zeigen; bis zur Antwort keine Werbung.
    case askConsent
    /// iOS hat noch nicht nach Tracking gefragt; bis zur Antwort kein SDK, keine eigene Abfrage.
    case awaitingTracking
    /// SDK darf laufen.
    case run(personalized: Bool)

    var allowsSDK: Bool {
        if case .run = self { return true }
        return false
    }
}

/// Die einzigen Stellen, an denen Werbung erscheinen darf.
enum AdPlacement: Equatable {
    /// Banner unten in der Fahrten-Liste (ruhige Listenansicht).
    case tripsBanner
    /// Interstitial, nachdem der Nutzer in der App den Parkplatz gesichert hat.
    case afterParkingSaved
    /// Interstitial, nachdem der Nutzer in der App die Fahrt beendet hat.
    case afterTripEnded

    var isInterstitial: Bool { self != .tripsBanner }
}

enum AdGate {
    /// Mindestabstand zwischen zwei Interstitials.
    static let interstitialCooldown: TimeInterval = 180

    /// App-ID aus Info.plist: leer, nur Leerzeichen oder unaufgelöste Build-Variable → keine ID.
    static func normalizedAppID(_ raw: Any?) -> String? {
        guard let text = raw as? String else { return nil }
        let id = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, !id.hasPrefix("$(") else { return nil }
        return id
    }

    /// Anbieter + IDs aus Info.plist zu einer Konfiguration auflösen. nil (= Werbung aus), wenn
    /// der Anbieter fehlt, unbekannt oder „none" ist, sein SDK nicht im Build steckt (`compiled`)
    /// oder seine Pflicht-IDs fehlen. LevelPlay braucht App-Key und mindestens eine Ad-Unit.
    static func resolveConfig(provider rawProvider: Any?,
                              startioAppID: Any?,
                              levelPlayAppKey: Any?,
                              levelPlayBannerUnit: Any?,
                              levelPlayInterstitialUnit: Any?,
                              compiled: Set<AdProviderKind>) -> AdConfig? {
        guard let name = normalizedAppID(rawProvider)?.lowercased(),
              let kind = AdProviderKind(rawValue: name),
              kind != .none,
              compiled.contains(kind) else { return nil }
        switch kind {
        case .startio:
            guard let id = normalizedAppID(startioAppID) else { return nil }
            return AdConfig(provider: .startio, appKey: id, bannerUnit: nil, interstitialUnit: nil)
        case .levelplay:
            guard let key = normalizedAppID(levelPlayAppKey) else { return nil }
            let banner = normalizedAppID(levelPlayBannerUnit)
            let inter = normalizedAppID(levelPlayInterstitialUnit)
            guard banner != nil || inter != nil else { return nil }
            return AdConfig(provider: .levelplay, appKey: key, bannerUnit: banner, interstitialUnit: inter)
        case .none:
            return nil
        }
    }

    static func decide(isPro: Bool,
                       isAutomation: Bool,
                       config: AdConfig?,
                       region: AdRegion,
                       consent: AdConsent?) -> AdDecision {
        decide(isPro: isPro, isAutomation: isAutomation, appID: config?.appKey, region: region, consent: consent)
    }

    static func decide(isPro: Bool,
                       isAutomation: Bool,
                       appID: String?,
                       region: AdRegion,
                       consent: AdConsent?) -> AdDecision {
        if isPro { return .off(.pro) }
        if isAutomation { return .off(.automation) }
        guard normalizedAppID(appID) != nil else { return .off(.noAppID) }
        switch consent {
        case .personalized: return .run(personalized: true)
        case .nonPersonalized: return .run(personalized: false)
        case nil:
            // Außerhalb der Einwilligungsländer: personalisiert, abschaltbar in den Einstellungen.
            return region == .consentRequired ? .askConsent : .run(personalized: true)
        }
    }

    /// Banner nur in der Fahrten-Liste und nur, wenn das SDK läuft und bereit ist.
    static func mayShowBanner(_ placement: AdPlacement, decision: AdDecision, sdkReady: Bool) -> Bool {
        placement == .tripsBanner && decision.allowsSDK && sdkReady
    }

    /// Interstitial: nur an den zwei erlaubten Momenten, nie über Paywall/Kauf/Einrichtung,
    /// höchstens einmal pro `interstitialCooldown`.
    static func mayShowInterstitial(_ placement: AdPlacement,
                                    decision: AdDecision,
                                    sdkReady: Bool,
                                    adLoaded: Bool,
                                    blockingUI: Bool,
                                    lastShown: Date?,
                                    now: Date) -> Bool {
        guard placement.isInterstitial, decision.allowsSDK, sdkReady, adLoaded, !blockingUI else { return false }
        guard let lastShown else { return true }
        let elapsed = now.timeIntervalSince(lastShown)
        // Uhr zurückgestellt (elapsed < 0): lieber keine Werbung als eine Serie.
        return elapsed >= interstitialCooldown
    }

    // MARK: iOS-Tracking-Abfrage (ab 1.1)
    //
    // Reihenfolge seit 1.1 (App Review Dez. 2026, 2.1: ATT-Dialog muss ohne Umweg erscheinen):
    //  1. Gratis-Version kommt nach vorn → iOS fragt sofort nach Tracking (vor eigener Abfrage, vor SDK).
    //  2. Erst mit einer iOS-Antwort geht es weiter; zeigt iOS den Dialog still nicht (Stand bleibt
    //     offen), passiert nichts und beim nächsten Vordergrund wird erneut gefragt.
    //  3. Tracking abgelehnt → nur nicht personalisierte Werbung, keine eigene Abfrage mehr nötig.
    //     Tracking erlaubt → bisherige Regeln (EWR/UK/CH: eigene Abfrage Ja/Nein).

    /// Ob iOS jetzt nach Tracking fragen soll: nur Gratis-Version mit Werbe-Konfiguration, nie in
    /// Tests/Screenshots, nur mit App im Vordergrund und nur, solange iOS noch keine Antwort hat.
    static func shouldAskTracking(isPro: Bool,
                                  isAutomation: Bool,
                                  hasConfig: Bool,
                                  appActive: Bool,
                                  tracking: IdfaReply) -> Bool {
        !isPro && !isAutomation && hasConfig && appActive && tracking == .open
    }

    /// Entscheidung inklusive iOS-Tracking-Stand. Pro/Tests/fehlende IDs schalten wie bisher ab.
    static func decide(isPro: Bool,
                       isAutomation: Bool,
                       config: AdConfig?,
                       region: AdRegion,
                       consent: AdConsent?,
                       tracking: IdfaReply) -> AdDecision {
        let plain = decide(isPro: isPro, isAutomation: isAutomation, config: config,
                           region: region, consent: consent)
        if case .off = plain { return plain }
        switch tracking {
        case .open: return .awaitingTracking
        case .refused: return .run(personalized: false)
        case .allowed: return plain
        }
    }
}

/// iOS-Antwort auf die Tracking-Abfrage, ohne Bezug zum ATT-Framework (testbar).
enum IdfaReply: Equatable {
    /// iOS hat (noch) nicht gefragt oder der Dialog kam nicht zustande.
    case open
    case allowed
    /// Abgelehnt oder durch Gerätevorgaben gesperrt.
    case refused
}
