import Foundation

// Gratisversion ab 1.2: ein 320×50-Banner unter der Fangliste und der Statistik.
// Diese Datei kennt kein SDK und keine UI — sie ist die prüfbare Regel dahinter.
//
// Was das Werbe-SDK NIE bekommt: Fänge, Gewässer, Ausflüge, Regeln, Fotos, Angler-/Vereinsdaten.
// Fangbuch nutzt keinen Standort. Die Schnittstelle `JettyAdSource` nimmt nur den appKey und
// das Einwilligungs-Flag entgegen; es gibt schlicht keinen Weg, App-Daten durchzureichen.

/// Antwort auf „Darf der Werbepartner Geräte-Kennungen nutzen?".
enum JettyConsent: String, CaseIterable, Sendable {
    /// Ja: personalisierte Werbung, danach fragt iOS per App-Tracking-Transparenz.
    case personal
    /// Nein: neutrale Werbung ohne Kennungen, kein ATT-Dialog.
    case neutral
}

/// Banner-Einrichtung aus der Info.plist:
/// `FBJettyAds` (Anbieter-Schalter), `FBJettyAdsKey`, `FBJettyAdsUnit`.
/// Ist irgendein Teil „off", leer, unaufgelöst oder ein Platzhalter, gibt es keine Einrichtung
/// — und damit eine werbefreie App.
struct JettyBoardSetup: Equatable, Sendable {
    static let switchKey = "FBJettyAds"
    static let appKeyKey = "FBJettyAdsKey"
    static let unitKey = "FBJettyAdsUnit"
    /// Der einzige Anbieter, den Fangbuch kennt.
    static let supportedProvider = "levelplay"

    let appKey: String
    let unitID: String

    init?(provider: Any?, appKey: Any?, unitID: Any?) {
        guard let name = JettyBoardRules.usable(provider),
              name.lowercased() == Self.supportedProvider,
              let key = JettyBoardRules.usable(appKey),
              let unit = JettyBoardRules.usable(unitID) else { return nil }
        self.appKey = key
        self.unitID = unit
    }

    init?(infoPlist: [String: Any]?) {
        self.init(provider: infoPlist?[Self.switchKey],
                  appKey: infoPlist?[Self.appKeyKey],
                  unitID: infoPlist?[Self.unitKey])
    }
}

enum JettyBoardRules {
    /// Startargumente, unter denen niemals Werbe-Code läuft.
    static let automationArguments: Set<String> = ["-uitest", "-uiScreenshots"]
    /// UI-Test: Werbeplatz als Attrappe zeigen (wirkt nur zusammen mit `-uitest`).
    static let dummyArgument = "-fbJettyDummy"
    /// UI-Test: App verhält sich wie gekauft (wirkt nur zusammen mit `-uitest`).
    static let proArgument = "-fbProUnlocked"

    /// Ein Info.plist-Wert ist nur brauchbar, wenn er getrimmt nicht leer ist, keine
    /// unaufgelöste Build-Variable `$(…)` und kein Platzhalter.
    static func usable(_ raw: Any?) -> String? {
        guard let text = (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, !text.hasPrefix("$(") else { return nil }
        let folded = text.lowercased()
        if folded == "off" { return nil }
        let markers = ["platzhalter", "placeholder", "todo"]
        return markers.contains(where: folded.contains) ? nil : text
    }

    /// Läuft die App unter XCTest, UI-Test oder Screenshot-Lauf?
    static func isAutomated(arguments: [String], environment: [String: String]) -> Bool {
        if arguments.contains(where: automationArguments.contains) { return true }
        return environment["XCTestConfigurationFilePath"] != nil
    }

    static func wantsDummy(arguments: [String]) -> Bool {
        arguments.contains("-uitest") && arguments.contains(dummyArgument)
    }

    static func forcesPro(arguments: [String]) -> Bool {
        arguments.contains("-uitest") && arguments.contains(proArgument)
    }

    /// Die harte Regel für den SDK-Start. Alle Bedingungen müssen gleichzeitig gelten:
    /// Käufe geprüft, kein Pro, keine Automation, vollständige Einrichtung, Frage beantwortet.
    static func mayBootSDK(purchasesVerified: Bool, isPro: Bool, automated: Bool,
                           config: JettyBoardSetup?, consent: JettyConsent?) -> Bool {
        purchasesVerified && !isPro && !automated && config != nil && consent != nil
    }

    /// Ob überhaupt ein Werbeplatz (Frage oder Banner) existiert.
    static func reservesSlot(isPro: Bool, automated: Bool, canServe: Bool, dummy: Bool) -> Bool {
        guard !isPro else { return false }
        if dummy { return true }
        return canServe && !automated
    }

    /// ATT nur nach einem „Ja", nie in Automation, nie für Pro.
    static func mayAskTracking(consent: JettyConsent, automated: Bool, isPro: Bool) -> Bool {
        consent == .personal && !automated && !isPro
    }
}
