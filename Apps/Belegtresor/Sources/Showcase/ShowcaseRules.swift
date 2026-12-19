import Foundation

// Werbung im Belegtresor (ab 1.2): ein 320×50-Banner in der Gratisversion, nur auf den
// Übersichten „Tresor“ und „Ablaufend“. Diese Datei hängt an keinem Werbe-SDK und keiner UI,
// sie ist deshalb komplett per Unit-Test prüfbar.
//
// Grundsatz: Belege, Beträge, Fotos, Händler und Notizen gehen nie an das SDK. Der Werbe-Code
// bekommt ausschließlich appKey, Banner-ID und ein Ja/Nein für personalisierte Werbung.
//
// Seit Build 10 stellt Belegtresor keine eigene Ja/Nein-Frage zur Werbung; es entscheidet allein
// der iOS-Dialog (App-Tracking-Transparenz). Ab 1.3 kommt er beim ersten aktiven Start nach dem
// Onboarding von selbst; die Erklärung am Werbeplatz bleibt nur als Rückfall, falls iOS still bleibt.
// Personalisiert wird nur, wenn iOS die Werbe-ID freigibt.

/// Stand der App-Tracking-Transparenz, so wie iOS ihn für Belegtresor meldet.
enum VaultAdIDPermission: Sendable, Equatable {
    /// iOS hat noch nicht gefragt.
    case notAskedYet
    /// Freigegeben: Der Werbepartner darf die Werbe-ID nutzen.
    case granted
    /// Abgelehnt oder vom Gerät/Profil gesperrt: nur neutrale Werbung.
    case withheld
}

/// Einrichtung aus der Info.plist. Fehlt etwas, steht der Schalter auf „off“ oder ist ein Wert
/// ein Platzhalter, gibt es keine Einrichtung, und die App bleibt vollständig werbefrei.
struct ShowcaseSetup: Equatable, Sendable {
    /// Info.plist-Schlüssel (project.yml, Ziel Belegtresor).
    static let modeKey = "VaultShowcase"
    static let appKeyKey = "VaultShowcaseAppKey"
    static let bannerKey = "VaultShowcaseBannerID"
    /// Einziger Wert, der Werbung einschaltet. Alles andere, auch „off“, heißt werbefrei.
    static let enabledMode = "levelplay"

    let appKey: String
    let bannerID: String

    init?(mode: Any?, appKey: Any?, bannerID: Any?) {
        guard ShowcaseRules.cleaned(mode)?.lowercased() == Self.enabledMode,
              let key = ShowcaseRules.cleaned(appKey),
              let banner = ShowcaseRules.cleaned(bannerID) else { return nil }
        self.appKey = key
        self.bannerID = banner
    }

    init?(infoPlist: [String: Any]?) {
        self.init(mode: infoPlist?[Self.modeKey],
                  appKey: infoPlist?[Self.appKeyKey],
                  bannerID: infoPlist?[Self.bannerKey])
    }
}

enum ShowcaseRules {
    /// Platzhalter, die nie als echter Wert durchgehen dürfen.
    private static let placeholderMarkers = ["PLATZHALTER", "PLACEHOLDER", "TODO", "XXXX", "CHANGEME"]

    /// Brauchbarer Info.plist-Wert: getrimmt, nicht leer, keine unaufgelöste Build-Variable,
    /// kein Platzhalter. Sonst `nil`.
    static func cleaned(_ raw: Any?) -> String? {
        guard let text = (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty,
              !text.contains("$(") else { return nil }
        let upper = text.uppercased()
        guard !placeholderMarkers.contains(where: { upper.contains($0) }) else { return nil }
        return text
    }

    /// Darf der Werbeplatz (Frage oder Banner) überhaupt erscheinen?
    /// - `ownershipKnown`: Die eigene Kaufprüfung ist abgeschlossen. Vorher nie Werbung, damit ein
    ///   Pro-Kunde auch nicht für einen Augenblick als Gratisnutzer behandelt wird.
    /// - `mock`: Testplatz für UI-Tests. Zählt nur unter Automation.
    static func showsSlot(ownershipKnown: Bool, owner: Bool, automated: Bool,
                          configured: Bool, mock: Bool) -> Bool {
        guard ownershipKnown, !owner else { return false }
        if automated { return mock }
        return configured
    }

    /// Darf das echte Werbe-SDK starten? Nie für Käufer, nie unter Automation (UI-Tests,
    /// Screenshots), nie vor der Kaufprüfung, nie ohne Einrichtung und nie, bevor iOS
    /// geantwortet hat: `introDone` allein reicht nicht, iOS muss den Stand auch tatsächlich
    /// entschieden melden (Altnutzer aus 1.2 können „Weiter“ gemerkt haben, ohne dass iOS fragte).
    static func sdkLaunchAllowed(ownershipKnown: Bool, owner: Bool, automated: Bool,
                                 keys: ShowcaseSetup?, introDone: Bool,
                                 permission: VaultAdIDPermission) -> Bool {
        ownershipKnown && !owner && !automated && keys != nil && introDone && permission != .notAskedYet
    }

    /// Gilt ein gespeichertes „Weiter“ beim Start noch? Nur, wenn iOS inzwischen entschieden hat.
    /// Meldet iOS weiter „noch nicht gefragt“, wird das Merkzeichen verworfen, damit der
    /// Start-Dialog greift. Unter Automation bleibt der gespeicherte Stand unangetastet.
    static func keepsStoredIntro(_ stored: Bool, permission: VaultAdIDPermission, automated: Bool) -> Bool {
        guard stored else { return false }
        if automated { return true }
        return permission != .notAskedYet
    }

    /// Nach der Erklärung fragt immer iOS selbst, solange iOS noch nicht gefragt hat.
    /// Nie unter Automation, nie für Käufer.
    static func needsSystemPrompt(_ permission: VaultAdIDPermission, automated: Bool, owner: Bool) -> Bool {
        permission == .notAskedYet && !automated && !owner
    }

    /// Personalisierte Werbung ausschließlich bei Freigabe durch iOS.
    static func allowsPersonalisedAds(_ permission: VaultAdIDPermission) -> Bool {
        permission == .granted
    }
}
