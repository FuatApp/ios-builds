import Foundation

// Gratisversion ab 1.2: ein 320×50-Banner unter der Fangliste und der Statistik.
// Diese Datei kennt kein SDK und keine UI — sie ist die prüfbare Regel dahinter.
//
// Was das Werbe-SDK NIE bekommt: Fänge, Gewässer, Ausflüge, Regeln, Fotos, Angler-/Vereinsdaten.
// Fangbuch nutzt keinen Standort. Die Schnittstelle `JettyAdSource` nimmt nur den appKey und
// ein Ja/Nein für passende Werbung entgegen; es gibt schlicht keinen Weg, App-Daten durchzureichen.
//
// Ab Build 7: Fangbuch stellt KEINE eigene Ja/Nein-Frage mehr; es entscheidet allein der
// iOS-Dialog (App-Tracking-Transparenz). Ab 1.3 kommt dieser Dialog direkt beim ersten Start nach
// dem Onboarding; der Hinweis mit „Weiter“ am Werbeplatz bleibt nur als Ausweg, falls iOS ihn
// still unterdrückt hat. Passende Werbung gibt es nur, wenn iOS „erlaubt“ meldet.

/// Was iOS zur App-Tracking-Transparenz für Fangbuch gerade meldet.
enum JettyTrackingAnswer: Sendable, Equatable {
    /// iOS hat noch nicht gefragt.
    case open
    /// Erlaubt — der Werbepartner darf die Werbe-ID nutzen.
    case allowed
    /// Abgelehnt oder durch Gerät/Profil gesperrt — nur neutrale Werbung.
    case declined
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
        guard let name = JettyBoardRules.plistValue(provider),
              name.lowercased() == Self.supportedProvider,
              let key = JettyBoardRules.plistValue(appKey),
              let unit = JettyBoardRules.plistValue(unitID) else { return nil }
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

    /// Ein Info.plist-Wert zählt nur, wenn er getrimmt nicht leer ist, keine
    /// unaufgelöste Build-Variable `$(…)` und kein Platzhalter.
    static func plistValue(_ raw: Any?) -> String? {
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

    /// Wann das Werbenetz aufwachen darf. Alles muss gleichzeitig gelten:
    /// Käufe geprüft, kein Pro, keine Automation, vollständige Einrichtung, Hinweis erledigt
    /// und (ab 1.3) eine Antwort von iOS auf die Tracking-Frage.
    static func canWakeNetwork(storeChecked: Bool, paid: Bool, underTest: Bool,
                               setup: JettyBoardSetup?, noticeSeen: Bool, iosAnswered: Bool) -> Bool {
        storeChecked && !paid && !underTest && setup != nil && noticeSeen && iosAnswered
    }

    /// Ob überhaupt ein Werbeplatz (Hinweis oder Banner) existiert.
    static func holdsSlot(paid: Bool, underTest: Bool, servable: Bool, dummy: Bool) -> Bool {
        guard !paid else { return false }
        if dummy { return true }
        return servable && !underTest
    }

    /// Der iOS-Dialog kommt nach „Weiter“ immer, solange iOS noch nicht gefragt hat —
    /// nie in Automation, nie für Pro.
    static func showsSystemDialog(for answer: JettyTrackingAnswer, underTest: Bool, paid: Bool) -> Bool {
        answer == .open && !underTest && !paid
    }

    /// Passende (personalisierte) Werbung ausschließlich bei „erlaubt“ von iOS.
    static func matchedAds(_ answer: JettyTrackingAnswer) -> Bool {
        answer == .allowed
    }
}
