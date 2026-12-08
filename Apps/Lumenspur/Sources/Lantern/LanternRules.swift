import Foundation

/// Orte in der App, an denen gefragt wird, ob Werbung erscheinen darf.
enum LanternSpot: CaseIterable {
    case launch, home, finder, exposing, develop, afterSave, shelf, knobs, leaflet

    /// Banner nur in Galerie und Einstellungen; nie im Sucher, nie während der Belichtung.
    var takesBanner: Bool { self == .shelf || self == .knobs }
}

/// iOS-Tracking-Erlaubnis in eigenen Worten.
enum TrackStance: String, Equatable {
    case undecided, granted, declined, blocked

    var labelKey: String { "knobs.ads.att.\(rawValue)" }
}

/// Zugangsdaten zum Werbe-SDK aus der Info.plist (LumenspurAdKit*). Fehlt etwas: keine Werbung.
struct AdKitLicence: Equatable {
    let appKey: String
    let bannerID: String?
    let fullscreenID: String?
    let bonusID: String?

    static func read(_ info: [String: Any]?) -> AdKitLicence? {
        guard let info, (info["LumenspurAdKit"] as? String)?.lowercased() == "levelplay",
              let key = filled(info["LumenspurAdKitKey"]) else { return nil }
        return AdKitLicence(appKey: key, bannerID: filled(info["LumenspurAdKitBanner"]),
                            fullscreenID: filled(info["LumenspurAdKitInterstitial"]),
                            bonusID: filled(info["LumenspurAdKitRewarded"]))
    }

    private static func filled(_ value: Any?) -> String? {
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespaces), !text.isEmpty,
              !text.hasPrefix("$(") else { return nil }
        return text
    }
}

/// Takt der Vollbild-Werbung nach dem Sichern: höchstens jedes dritte Sichern, frühestens drei
/// Minuten nach der letzten. Zählt nur in der Gratisversion.
struct SaveCadence: Codable, Equatable {
    static let every = 3
    static let pause: TimeInterval = 180

    var savesSinceShown = 0
    var lastShown: Date?

    mutating func countSave() { savesSinceShown += 1 }

    func due(now: Date) -> Bool {
        guard savesSinceShown >= Self.every else { return false }
        guard let previous = lastShown else { return true }
        return now.timeIntervalSince(previous) >= Self.pause
    }

    mutating func markShown(now: Date) {
        savesSinceShown = 0
        lastShown = now
    }
}

/// Zustand der Werbung als reine Daten: wann der Hinweis kommt, wann das SDK startet, ob personalisiert.
struct LanternState: Equatable {
    enum Engine: Equatable { case dormant, starting, running, failed }

    /// Pro ist gekauft (oder Prüfung steht noch aus = nil).
    var pro: Bool?
    var licensed: Bool
    var sdkLinked: Bool
    var scripted: Bool
    var noticeRead = false
    var stance = TrackStance.undecided
    var engine = Engine.dormant

    /// Ob Werbung überhaupt ein Thema ist: Gratis, Zugang da, SDK verlinkt, kein Testlauf.
    var adsInPlay: Bool { pro == false && licensed && sdkLinked && !scripted }

    /// Der neutrale Hinweis mit „Weiter“ erscheint einmal, bevor das SDK startet.
    var showsNotice: Bool { adsInPlay && !noticeRead }

    /// Nach dem Hinweis fragt iOS selbst, solange noch nicht entschieden.
    var asksSystem: Bool { adsInPlay && noticeRead && stance == .undecided }

    /// SDK starten: Hinweis gelesen, iOS-Abfrage erledigt, noch nicht gestartet.
    var readyToStart: Bool { adsInPlay && noticeRead && stance != .undecided && engine == .dormant }

    /// Personalisierte Werbung nur mit iOS-Erlaubnis.
    var personalized: Bool { stance == .granted }

    /// Werbung darf jetzt erscheinen.
    var canAir: Bool { adsInPlay && engine == .running }
}
