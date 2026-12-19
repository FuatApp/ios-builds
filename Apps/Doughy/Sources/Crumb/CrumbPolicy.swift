import Foundation

// Doughys Werbestreifen: genau ein 320×50-Banner, nur für Gratisnutzer, nur im Backjournal und
// im Teig-Rechner. Diese Datei importiert kein SDK und kein UI und ist damit komplett unit-testbar.

/// Eigene Wahl im Abschnitt „Werbung" der Einstellungen (ab 1.2 nur noch dort; bis 1.1 auch am Streifen).
/// Sie kann passende Werbung nur abschalten, nie gegen iOS einschalten: Grundlage bleibt die ATT-Antwort.
enum CrumbConsent: String, CaseIterable, Sendable {
    /// Passende Werbung, sofern iOS das Tracking erlaubt hat.
    case personal
    /// Immer allgemeine Werbung, egal was iOS meldet.
    case neutral
}

/// Was iOS zur App-Tracking-Transparenz meldet, auf drei Fälle verdichtet.
enum CrumbTracking: Sendable, Equatable {
    /// iOS hat noch nicht gefragt (`.notDetermined`).
    case undecided
    /// „Erlauben" (`.authorized`).
    case allowed
    /// Abgelehnt, eingeschränkt oder „Apps erlauben, Tracking anzufordern" aus.
    case refused
}

/// Was die Info.plist über die Werbung sagt (`DoughyCrumb`, `DoughyCrumbKey`, `DoughyCrumbUnit`).
/// Fehlt ein Teil oder steht „off" im Schalter, gibt es keine Konfiguration und damit keine Werbung.
struct CrumbConfig: Equatable, Sendable {
    static let switchKey = "DoughyCrumb"
    static let appKeyKey = "DoughyCrumbKey"
    static let unitKey = "DoughyCrumbUnit"
    /// Der einzige Wert, der Werbung einschaltet.
    static let levelPlay = "levelplay"

    let appKey: String
    let bannerUnit: String

    init?(info: [String: Any]?) {
        guard let info,
              CrumbPolicy.usable(info[Self.switchKey])?.lowercased() == Self.levelPlay,
              let key = CrumbPolicy.usable(info[Self.appKeyKey]),
              let unit = CrumbPolicy.usable(info[Self.unitKey]) else { return nil }
        appKey = key
        bannerUnit = unit
    }
}

/// Die Regeln, an denen der Werbestreifen hängt.
enum CrumbPolicy {
    /// Wert aus der Info.plist, sofern er wirklich gesetzt ist: kein Leerstring, keine
    /// unersetzte Build-Variable und kein Platzhalter („TODO", „PLATZHALTER", „xxx" …).
    static func usable(_ raw: Any?) -> String? {
        guard let string = raw as? String else { return nil }
        let value = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty || value.contains("$(") { return nil }
        let markers = ["TODO", "PLATZHALTER", "PLACEHOLDER", "XXX"]
        if markers.contains(where: { value.uppercased().contains($0) }) { return nil }
        return value
    }

    /// Ob das SDK überhaupt initialisiert werden darf. Alle Bedingungen müssen gleichzeitig gelten:
    /// Käufe geprüft, kein Pro, keine Automation (UI-Test, Screenshots, Reels), Konfiguration da,
    /// und iOS hat die Tracking-Frage entschieden (ab 1.2: erst nach der ATT-Antwort).
    static func mayBootNetwork(purchasesVerified: Bool, isPro: Bool, automation: Bool,
                               config: CrumbConfig?, tracking: CrumbTracking) -> Bool {
        purchasesVerified && !isPro && !automation && config != nil && tracking != .undecided
    }

    /// Ob jetzt der iOS-Dialog der App-Tracking-Transparenz kommen soll (ab 1.2, App Review 19.12.2026):
    /// Gratisversion mit echtem Werbestreifen, App im Vordergrund (sonst zeigt iOS nichts), iOS hat
    /// noch nicht gefragt. Nie in Automation, nie für Pro, nie vor der Kaufprüfung.
    static func mayPromptTracking(appActive: Bool, purchasesVerified: Bool, isPro: Bool,
                                  automation: Bool, hasNetwork: Bool, tracking: CrumbTracking) -> Bool {
        appActive && purchasesVerified && !isPro && !automation && hasNetwork && tracking == .undecided
    }

    /// Passende (personalisierte) Werbung nur, wenn iOS „Erlauben" meldet und die eigene Wahl in den
    /// Einstellungen nicht auf „allgemein" steht.
    static func personalAds(tracking: CrumbTracking, consent: CrumbConsent?) -> Bool {
        tracking == .allowed && consent != .neutral
    }

    /// Ob überhaupt ein Werbestreifen (Frage, Platzhalter oder Banner) auf dem Bildschirm steht.
    /// `mockSlot` ist der UI-Test-Modus, der den Platz ohne SDK zeigt.
    static func showsStrip(purchasesVerified: Bool, isPro: Bool, automation: Bool,
                           hasNetwork: Bool, mockSlot: Bool) -> Bool {
        guard purchasesVerified, !isPro else { return false }
        if mockSlot { return true }
        return hasNetwork && !automation
    }
}
