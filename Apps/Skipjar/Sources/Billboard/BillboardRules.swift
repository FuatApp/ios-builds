import Foundation

/// Antwort auf die iOS-Frage „App-Tracking erlauben?“.
enum TrackingAnswer: String, Codable, CaseIterable {
    case open
    case yes
    case no
    case locked
}

/// Wo in der App etwas angezeigt wird. Begleiter, Drang-Welle und Karte bleiben immer ohne Werbung.
enum AdSpot: CaseIterable {
    case jar
    case circle
    case more
    case buddy
    case wave
    case card

    var carriesBanner: Bool {
        switch self {
        case .jar, .circle, .more: return true
        case .buddy, .wave, .card: return false
        }
    }
}

/// Zugangsdaten aus der Info.plist (SkipjarAds*). Fehlt etwas oder steht „off“, gibt es keine Werbung.
struct BillboardKeys: Equatable {
    let appKey: String
    let banner: String
    let interstitial: String
    let rewarded: String

    static func from(_ info: [String: Any]?) -> BillboardKeys? {
        guard let info, (info["SkipjarAds"] as? String)?.lowercased() == "levelplay" else { return nil }
        let values = ["SkipjarAdsKey", "SkipjarAdsBanner", "SkipjarAdsInterstitial", "SkipjarAdsRewarded"]
            .map { (info[$0] as? String)?.trimmingCharacters(in: .whitespaces) ?? "" }
        guard values.allSatisfy({ !$0.isEmpty && !$0.contains("$(") }) else { return nil }
        return BillboardKeys(appKey: values[0], banner: values[1], interstitial: values[2], rewarded: values[3])
    }
}

/// Vollbild-Takt: frühestens nach jedem dritten Teilen und mit vier Minuten Ruhe dazwischen.
struct ShareRhythm: Codable, Equatable {
    static let everyNthShare = 3
    static let quietSeconds: TimeInterval = 240

    var sharesSinceLast = 0
    var previousShow: Date?

    mutating func countShare() { sharesSinceLast += 1 }

    func isDue(at moment: Date) -> Bool {
        guard sharesSinceLast >= ShareRhythm.everyNthShare else { return false }
        guard let earlier = previousShow else { return true }
        return moment.timeIntervalSince(earlier) >= ShareRhythm.quietSeconds
    }

    mutating func markShown(at moment: Date) {
        sharesSinceLast = 0
        previousShow = moment
    }
}

/// Zustand des Werbe-SDK.
enum PipeState: Equatable {
    case idle
    case booting
    case live
    case failed
}

/// Alle Bedingungen auf einen Blick. Reine Werte, damit Tests jede Kombination prüfen.
struct BillboardGate: Equatable {
    /// nil, solange der Kauf-Status noch nicht feststeht
    var pro: Bool?
    var hasKeys: Bool
    var sdkLinked: Bool
    var rehearsal: Bool
    var noticeSeen = false
    var answer = TrackingAnswer.open
    var pipe = PipeState.idle

    /// Werbung kommt grundsätzlich in Frage: Gratisversion, Zugang da, SDK verlinkt, kein Testlauf.
    var adsPossible: Bool { pro == false && hasKeys && sdkLinked && !rehearsal }
    /// Der eigene Hinweis (ein Knopf „Weiter“) steht noch aus.
    var wantsNotice: Bool { adsPossible && !noticeSeen }
    /// iOS fragt nur, solange noch nichts entschieden ist.
    var asksTracking: Bool { answer == .open }
    var mayBoot: Bool { adsPossible && noticeSeen && answer != .open && (pipe == .idle || pipe == .failed) }
    var mayShow: Bool { adsPossible && pipe == .live }
    /// Personalisierte Werbung nur mit ausdrücklichem Ja.
    var personal: Bool { answer == .yes }
}
