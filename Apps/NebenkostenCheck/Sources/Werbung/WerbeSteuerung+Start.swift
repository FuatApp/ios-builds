import AppTrackingTransparency
import Foundation

extension WerbeSteuerung {
    /// Startargumente der UI-Tests: Werbeplatz als Attrappe zeigen / als Abonnent starten.
    static let flagWerbeplatz = "-uitestWerbeplatz"
    static let flagVollversion = "-uitestVollversion"

    /// Echte App: Einrichtung aus der Info.plist, LevelPlay nur wenn im Build, ATT über iOS.
    /// In UI-Tests (`-uitest`), Screenshot-Läufen (`-uiScreenshots`) und im XCTest-Host wird
    /// kein Netz-Objekt erzeugt, das SDK kann dort also gar nicht starten.
    static func fuerDieseApp() -> WerbeSteuerung {
        let argumente = ProcessInfo.processInfo.arguments
        let automation = argumente.contains("-uitest")
            || argumente.contains("-uiScreenshots")
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

        let netz: Werbenetz?
        #if canImport(IronSource)
        netz = automation ? nil : LevelPlayAnbindung()
        #else
        netz = nil
        #endif

        let speicher: UserDefaults
        if automation {
            // Testläufe beginnen immer vor der Aufklärung und berühren nie die echten Einstellungen.
            speicher = UserDefaults(suiteName: "nk.werbung.automation") ?? .standard
            speicher.removeObject(forKey: aufklaerungSchluessel)
        } else {
            speicher = .standard
        }

        return WerbeSteuerung(
            einrichtung: Werbeeinrichtung.lesen(Bundle.main.infoDictionary),
            automation: automation,
            attrappe: argumente.contains(flagWerbeplatz),
            vollversionErzwungen: automation && argumente.contains(flagVollversion),
            speicher: speicher,
            netz: netz,
            // Tests und Screenshot-Läufe fragen iOS nie; dort gilt „noch nicht gefragt“.
            freigabeLesen: { automation ? .ungefragt : iosFreigabe() },
            trackingAnfragen: {
                guard !automation, ATTrackingManager.trackingAuthorizationStatus == .notDetermined else { return }
                _ = await ATTrackingManager.requestTrackingAuthorization()
            }
        )
    }

    /// Echter iOS-Stand der App-Tracking-Transparenz für diese App.
    private static func iosFreigabe() -> WerbeIDFreigabe {
        switch ATTrackingManager.trackingAuthorizationStatus {
        case .authorized: return .erteilt
        case .notDetermined: return .ungefragt
        default: return .verweigert
        }
    }
}
