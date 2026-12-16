import Foundation

// SideLedger zeigt in der Gratisversion genau ein Banner (320×50) auf neutralen Übersichten.
// Diese Datei enthält nur Entscheidungen, kein SDK, kein UI: alles hier ist per Unit-Test prüfbar.
//
// Datenschutz-Grundsatz: An das Werbe-SDK gehen ausschließlich der LevelPlay-appKey, die
// Banner-Unit und ein Ja/Nein für zugeschnittene Anzeigen (aus dem iOS-Stand). Einnahmen, Kunden, Beträge oder Steuerwerte
// werden nie übergeben – es gibt dafür schlicht keine Schnittstelle.

// Seit 1.1 (Build 4, 16.12.2026) stellt SideLedger keine eigene Wahl zur Werbung mehr. Am Werbeplatz
// steht ein kurzer Hinweis mit genau einem Knopf; danach entscheidet allein der iOS-Dialog der
// App-Tracking-Transparenz (Apple 5.1.1(iv)). Zugeschnittene Anzeigen nur bei Freigabe durch iOS.

/// Wie iOS die Werbe-ID für SideLedger gerade freigibt (ATT-Stand, nicht eine eigene Wahl der App).
enum LedgerAdIDStatus: Sendable, Equatable {
    /// iOS hat noch nicht gefragt.
    case pendingSystemAsk
    /// Freigegeben: Der Werbepartner darf die Werbe-ID nutzen.
    case shared
    /// Abgelehnt, eingeschränkt oder per Profil gesperrt: nur allgemeine Anzeigen.
    case notShared
}

/// LevelPlay-Einrichtung aus der Info.plist (`LedgerAdNetwork`, `LedgerAdAppKey`, `LedgerAdBannerUnit`).
/// Fehlt etwas, steht der Schalter auf „off" oder ist ein Platzhalter eingetragen, gibt es keine
/// Einrichtung – die App ist dann komplett werbefrei.
struct AdNetworkConfig: Equatable, Sendable {
    static let supportedNetwork = "levelplay"
    static let infoKeys = (network: "LedgerAdNetwork", appKey: "LedgerAdAppKey", banner: "LedgerAdBannerUnit")

    let appKey: String
    let bannerUnit: String

    init?(network: Any?, appKey: Any?, bannerUnit: Any?) {
        guard AdPolicy.usableValue(network)?.lowercased() == Self.supportedNetwork,
              let key = AdPolicy.usableValue(appKey),
              let unit = AdPolicy.usableValue(bannerUnit) else { return nil }
        self.appKey = key
        self.bannerUnit = unit
    }

    init?(infoDictionary info: [String: Any]?) {
        self.init(network: info?[Self.infoKeys.network],
                  appKey: info?[Self.infoKeys.appKey],
                  bannerUnit: info?[Self.infoKeys.banner])
    }
}

/// Startbedingungen der App, aus Startargumenten und Prozess-Umgebung abgeleitet.
struct AdLaunchContext: Equatable, Sendable {
    /// UI-Test, Screenshot-Lauf oder Unit-Test-Host: Hier läuft nie Werbe-Code.
    let isAutomated: Bool
    /// Nur im UI-Test: Werbeplatz als Attrappe zeigen (ohne SDK), um die Platzierung zu prüfen.
    let showsStub: Bool
    /// Nur im UI-Test: so tun, als hätte die Person Pro gekauft.
    let simulatesOwner: Bool

    static let stubArgument = "-adStub"
    static let ownerArgument = "-adOwner"

    init(arguments: [String], environment: [String: String]) {
        let automated = arguments.contains("-uitest")
            || arguments.contains("-uiScreenshots")
            || environment["XCTestConfigurationFilePath"] != nil
        isAutomated = automated
        // Die Test-Schalter wirken nur zusammen mit `-uitest`; im Screenshot-Lauf bleibt alles werbefrei.
        let uiTest = arguments.contains("-uitest")
        showsStub = uiTest && arguments.contains(Self.stubArgument)
        simulatesOwner = uiTest && arguments.contains(Self.ownerArgument)
    }

    init(isAutomated: Bool, showsStub: Bool, simulatesOwner: Bool) {
        self.isAutomated = isAutomated
        self.showsStub = showsStub
        self.simulatesOwner = simulatesOwner
    }
}

enum AdPolicy {
    /// Präfix aller SideLedger-Produkte (Abos heute, ein späterer Lifetime-Kauf eingeschlossen).
    static let productPrefix = "de.appsjedewoche.sideledger."

    /// Getrimmter, nicht leerer Wert ohne unaufgelöste Build-Variable und ohne Platzhalter.
    static func usableValue(_ raw: Any?) -> String? {
        guard let text = (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, !text.hasPrefix("$(") else { return nil }
        let marker = text.uppercased()
        for placeholder in ["PLATZHALTER", "PLACEHOLDER", "TODO", "CHANGEME"] where marker.contains(placeholder) {
            return nil
        }
        return text
    }

    /// Besitzt die Person irgendein aktives SideLedger-Produkt (Abo, Lifetime, wiederhergestellt)?
    static func ownsFullVersion(activeProductIDs: some Sequence<String>) -> Bool {
        activeProductIDs.contains { $0.hasPrefix(productPrefix) }
    }

    /// Darf überhaupt ein Werbeplatz (Hinweis oder Banner) erscheinen?
    /// Erst wenn die Käufe geprüft sind, nie für Käufer, im Test nur als Attrappe.
    static func slotAllowed(purchasesVerified: Bool, ownsFullVersion: Bool,
                            context: AdLaunchContext, configured: Bool) -> Bool {
        guard purchasesVerified, !ownsFullVersion else { return false }
        if context.showsStub { return true }
        return configured && !context.isAutomated
    }

    /// Darf das LevelPlay-SDK jetzt initialisiert werden? Alle Bedingungen müssen gleichzeitig gelten;
    /// der Hinweis am Werbeplatz muss mit „Weiter“ bestätigt sein.
    static func sdkMayStart(purchasesVerified: Bool, ownsFullVersion: Bool,
                            context: AdLaunchContext, configured: Bool, primerDone: Bool) -> Bool {
        purchasesVerified && !ownsFullVersion && !context.isAutomated && !context.showsStub
            && configured && primerDone
    }

    /// Nach „Weiter“ zeigt iOS seinen Dialog, solange iOS noch nicht gefragt hat.
    /// Es gibt keinen App-Weg daran vorbei. Nie in Tests, nie für Käufer.
    static func systemAskDue(_ status: LedgerAdIDStatus, automated: Bool, owner: Bool) -> Bool {
        status == .pendingSystemAsk && !automated && !owner
    }

    /// Zugeschnittene Anzeigen ausschließlich mit Freigabe durch iOS.
    static func tailoredAdsAllowed(_ status: LedgerAdIDStatus) -> Bool {
        status == .shared
    }
}
