import Foundation

// Anzeigen in Shelf (ab 1.1): genau ein 320×50-Banner, nur für Leserinnen und Leser ohne Shelf Pro.
// Diese Datei kennt kein Werbe-SDK. Sie entscheidet nur und ist deshalb komplett per Unit-Test prüfbar.

// Seit 1.1 Build 4 stellt Shelf keine eigene Ja/Nein-Frage zur Werbung mehr (Apple 5.1.1(iv)):
// Am Werbeplatz steht ein „Vorsatzblatt“ mit genau einem Knopf. Danach entscheidet allein der
// iOS-Dialog der App-Tracking-Transparenz, und nur dessen Freigabe erlaubt passende Anzeigen.

/// Was iOS zur Werbe-ID von Shelf sagt (App-Tracking-Transparenz).
enum MarginIDAccess: Equatable, Sendable {
    /// iOS hat Shelf noch nicht fragen lassen.
    case unanswered
    /// Freigegeben: Anzeigen dürfen zu den eigenen Interessen passen.
    case shared
    /// Abgelehnt, im Profil gesperrt oder eingeschränkt: nur allgemeine Anzeigen.
    case notShared
}

/// Wie weit der Kaufstatus bekannt ist. Solange er `.unchecked` ist, zeigt Shelf keinen Werbeplatz
/// und startet nichts: Wer Pro hat, soll nie auch nur kurz als Gratisnutzer behandelt werden.
enum ProOwnership: Equatable, Sendable {
    case unchecked
    case free
    case owner
}

/// Lebenslauf des Werbe-SDK innerhalb einer App-Sitzung.
enum MarginSDKState: Equatable, Sendable {
    case idle
    case launching
    case running
    /// Start gescheitert. Shelf versucht es in dieser Sitzung nicht erneut (keine Schleife).
    case failed
}

/// Einrichtung aus der Info.plist: `ShelfMargin` (Anbieter-Schalter), `ShelfMarginAppKey`, `ShelfMarginUnit`.
/// Schalter „off“, leere Werte, `$(…)` oder Platzhalter ergeben `nil`. Dann ist Shelf werbefrei.
struct MarginConfig: Equatable, Sendable {
    static let supportedProvider = "levelplay"
    private static let rejectedMarkers = ["PLATZHALTER", "PLACEHOLDER", "TODO", "XXXX"]

    let appKey: String
    let bannerUnit: String

    init?(provider: Any?, appKey: Any?, bannerUnit: Any?) {
        guard Self.clean(provider)?.lowercased() == Self.supportedProvider,
              let key = Self.clean(appKey),
              let unit = Self.clean(bannerUnit) else { return nil }
        self.appKey = key
        self.bannerUnit = unit
    }

    init?(infoDictionary info: [String: Any]?) {
        self.init(provider: info?["ShelfMargin"],
                  appKey: info?["ShelfMarginAppKey"],
                  bannerUnit: info?["ShelfMarginUnit"])
    }

    /// Verwertbarer Info.plist-Text oder `nil`.
    static func clean(_ raw: Any?) -> String? {
        guard let text = (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, !text.hasPrefix("$(") else { return nil }
        let upper = text.uppercased()
        return rejectedMarkers.contains(where: upper.contains) ? nil : text
    }
}

/// Die Regel als eine einzige Entscheidung: Was gehört gerade an den Werbeplatz?
enum MarginPolicy {
    struct Situation: Equatable, Sendable {
        var ownership: ProOwnership
        /// UI-Test, Screenshot-Lauf oder Unit-Test-Host.
        var automation: Bool
        /// Nur im UI-Test: Platz ohne SDK darstellen.
        var placeholder: Bool
        var configured: Bool
        /// Ob das SDK überhaupt im Build verlinkt ist.
        var sdkLinked: Bool
        /// Ob das Vorsatzblatt am Werbeplatz mit „Weiter“ bestätigt wurde.
        var flyleafTurned: Bool
        var sdk: MarginSDKState
    }

    enum Decision: Equatable, Sendable {
        case noSlot
        case flyleaf
        case placeholder
        case launchSDK
        case waitForSDK
        case showBanner
    }

    static func decide(_ s: Situation) -> Decision {
        // 1. Pro oder (noch) ungeprüfter Kaufstatus: nie ein Werbeplatz.
        guard s.ownership == .free else { return .noSlot }
        // 2. UI-Test-Platzhalter: sichtbarer Platz, aber nie ein SDK.
        if s.placeholder { return s.flyleafTurned ? .placeholder : .flyleaf }
        // 3. Automation, fehlende Einrichtung oder kein SDK im Build: werbefrei.
        guard !s.automation, s.configured, s.sdkLinked else { return .noSlot }
        // 4. Erst das Vorsatzblatt (danach ggf. der iOS-Dialog), dann das SDK.
        guard s.flyleafTurned else { return .flyleaf }
        switch s.sdk {
        case .idle: return .launchSDK
        case .launching: return .waitForSDK
        case .running: return .showBanner
        case .failed: return .noSlot
        }
    }

    /// Nach „Weiter“ fragt iOS, solange iOS noch nicht gefragt hat. Nie für Pro, nie unter Automation.
    /// Shelf selbst bietet keinen Weg, diesen Dialog zu umgehen.
    static func wantsSystemAsk(_ access: MarginIDAccess, automation: Bool, ownership: ProOwnership) -> Bool {
        access == .unanswered && !automation && ownership == .free
    }

    /// Anzeigen passend zu den Interessen nur, wenn iOS die Werbe-ID freigegeben hat.
    static func tailored(_ access: MarginIDAccess) -> Bool {
        access == .shared
    }

    /// Ob die Werbe-Einstellungen (iOS-Stand der Werbe-ID + Knopf in die iOS-Einstellungen) erscheinen.
    static func offersSettings(_ s: Situation) -> Bool {
        guard s.ownership == .free else { return false }
        return s.placeholder || (!s.automation && s.configured && s.sdkLinked)
    }
}
