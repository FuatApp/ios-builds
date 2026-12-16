import Foundation

// Werbung in Nebenkosten-Check (ab 1.2): genau ein 320×50-Banner, nur in der Gratisversion,
// nur unten auf der Übersicht des Wissens-Tabs (BetrKV-Katalog, keine Nutzerdaten).
// Nie über Abrechnung, Positionen, Prüfbericht, Fristen, Scan, Paywall oder Onboarding.
// Diese Datei kennt weder SwiftUI noch ein Werbe-SDK und ist vollständig per Unit-Test prüfbar.
//
// Ab Build 6: keine eigene Wahl in der App, ob Werbung zugeschnitten sein darf. Am Werbeplatz
// steht eine kurze Aufklärung mit genau einem Knopf („Weiter“). Danach entscheidet allein der
// iOS-Dialog der App-Tracking-Transparenz; zugeschnitten wird nur, wenn iOS die Werbe-ID freigibt.

/// Was iOS (App-Tracking-Transparenz) für Nebenkosten-Check zur Werbe-ID meldet.
enum WerbeIDFreigabe: Sendable, Equatable, CaseIterable {
    /// iOS hat die Person noch nicht gefragt.
    case ungefragt
    /// Freigegeben: Der Werbepartner darf die Werbe-ID nutzen.
    case erteilt
    /// Abgelehnt, eingeschränkt oder auf dem Gerät gesperrt: nur neutrale Werbung.
    case verweigert
}

/// Einrichtung aus der Info.plist (`NKWerbenetz`, `NKWerbenetzSchluessel`, `NKWerbenetzBanner`).
/// `NKWerbenetz` = "off", leer oder ein Platzhalter heißt: Die App ist werbefrei, kein SDK-Start.
struct Werbeeinrichtung: Equatable, Sendable {
    static let schalterFeld = "NKWerbenetz"
    static let schluesselFeld = "NKWerbenetzSchluessel"
    static let bannerFeld = "NKWerbenetzBanner"
    /// Einziges unterstütztes Netz. Jeder andere Schalterwert schaltet die Werbung ab.
    static let levelPlay = "levelplay"

    let appSchluessel: String
    let bannerEinheit: String

    static func lesen(_ info: [String: Any]?) -> Werbeeinrichtung? {
        guard let info,
              WerbeRegel.brauchbar(info[schalterFeld])?.lowercased() == levelPlay,
              let schluessel = WerbeRegel.brauchbar(info[schluesselFeld]),
              let banner = WerbeRegel.brauchbar(info[bannerFeld]) else { return nil }
        return Werbeeinrichtung(appSchluessel: schluessel, bannerEinheit: banner)
    }
}

/// Alles, wovon abhängt, ob und was am Werbeplatz steht.
struct WerbeLage: Equatable, Sendable {
    /// Abo aktiv (StoreKit) oder UI-Test-Flag `-uitestVollversion`.
    var vollversion = false
    /// Erst `true`, nachdem `SubscriptionManager.refresh()` die Käufe geprüft hat.
    var kaeufeGeprueft = false
    /// UI-Test, Screenshot-Lauf oder XCTest-Host: nie ein echtes SDK.
    var automation = false
    /// `-uitestWerbeplatz`: Platz ohne SDK zeigen (nur zusammen mit `automation`).
    var attrappe = false
    /// Info-Schalter vollständig (`Werbeeinrichtung.lesen` != nil).
    var eingerichtet = false
    /// LevelPlay ist im Build verlinkt (nur Release, siehe levelplay.yml).
    var sdkImBuild = false
    /// Die Aufklärung am Werbeplatz wurde mit „Weiter“ bestätigt (einmalig, gespeichert).
    var aufklaerungGelesen = false
    /// Aktueller iOS-Stand der Werbe-ID-Freigabe.
    var freigabe: WerbeIDFreigabe = .ungefragt
}

enum WerbeRegel {
    /// Was am Werbeplatz steht.
    enum Platz: Equatable, Sendable {
        case keiner
        /// Aufklärung mit einem Knopf „Weiter“, keine Wahl.
        case aufklaerung
        case banner
        /// UI-Test: sichtbarer Rahmen statt Werbung.
        case attrappe
    }

    /// Info.plist-Wert prüfen: getrimmt, nicht leer, keine offene Build-Variable `$(…)`,
    /// kein Platzhalter (PLATZHALTER, PLACEHOLDER, TODO, XXX).
    static func brauchbar(_ roh: Any?) -> String? {
        guard let text = (roh as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, !text.hasPrefix("$(") else { return nil }
        let gross = text.uppercased()
        for marke in ["PLATZHALTER", "PLACEHOLDER", "TODO", "XXX"] where gross.contains(marke) {
            return nil
        }
        return text
    }

    static func platz(_ lage: WerbeLage) -> Platz {
        // Vor der Kaufprüfung gilt niemand als Gratisnutzer, ein Abonnent nie.
        guard lage.kaeufeGeprueft, !lage.vollversion else { return .keiner }
        if lage.automation {
            guard lage.attrappe else { return .keiner }
            return lage.aufklaerungGelesen ? .attrappe : .aufklaerung
        }
        guard lage.eingerichtet, lage.sdkImBuild else { return .keiner }
        return lage.aufklaerungGelesen ? .banner : .aufklaerung
    }

    /// Das SDK startet nur, wenn am Platz ein echtes Banner stehen darf, also nach Kaufprüfung,
    /// ohne Abo, außerhalb jeder Automation, mit Einrichtung und nach bestätigter Aufklärung.
    static func sdkDarfStarten(_ lage: WerbeLage) -> Bool {
        platz(lage) == .banner
    }

    /// Nach „Weiter“ fragt immer iOS selbst, solange iOS noch nicht gefragt hat.
    /// Nie für Abonnenten, nie unter Automation. Die App bietet keinen Weg am iOS-Dialog vorbei.
    static func systemDialogFaellig(_ lage: WerbeLage) -> Bool {
        lage.freigabe == .ungefragt && platz(lage) == .banner
    }

    /// Zugeschnittene (personalisierte) Werbung ausschließlich bei Freigabe durch iOS.
    static func zugeschnittenErlaubt(_ freigabe: WerbeIDFreigabe) -> Bool {
        freigabe == .erteilt
    }

    /// Abschnitt „Werbung“ (iOS-Stand + Knopf in die iOS-Einstellungen) nur, wo es Werbung gibt.
    static func einstellungSichtbar(_ lage: WerbeLage) -> Bool {
        platz(lage) != .keiner
    }
}
