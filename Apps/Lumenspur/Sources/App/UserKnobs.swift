import Foundation
import Observation

/// Dateiformat beim Sichern in „Fotos“.
enum StillFormat: String, CaseIterable, Identifiable {
    case jpeg, heif10
    var id: String { rawValue }
    var labelKey: String { "knobs.format.\(rawValue)" }
}

/// Einstellungen der App, in UserDefaults (Testläufe: eigener, geleerter Bereich).
@Observable
final class UserKnobs {
    @ObservationIgnored private let shelf: UserDefaults

    var format: StillFormat { didSet { shelf.set(format.rawValue, forKey: Memo.format) } }
    var wantsUHD: Bool { didSet { shelf.set(wantsUHD, forKey: Memo.uhd) } }
    var sixtyFrames: Bool { didSet { shelf.set(sixtyFrames, forKey: Memo.sixty) } }
    var shutterSound: Bool { didSet { shelf.set(shutterSound, forKey: Memo.sound) } }
    /// Countdown vor dem Start in Sekunden: 0, 3, 5 oder 10.
    var countdown: Int { didSet { shelf.set(countdown, forKey: Memo.countdown) } }
    /// Der erste Mediathek-Import ist auch ohne Pro frei.
    var firstImportUsed: Bool { didSet { shelf.set(firstImportUsed, forKey: Memo.firstImport) } }
    /// Probe-Gutscheine aus freiwilligen Werbevideos (je einer für Import oder langen Clip).
    var vouchers: Int { didSet { shelf.set(vouchers, forKey: Memo.vouchers) } }
    /// Clip in 12 statt 6 Sekunden (Pro).
    var longClip: Bool { didSet { shelf.set(longClip, forKey: Memo.longClip) } }
    /// Belichtungsuhr und Schlusszeile im Clip (Pro kann sie abschalten).
    var clipCaption: Bool { didSet { shelf.set(clipCaption, forKey: Memo.clipCaption) } }

    enum Memo {
        static let format = "lumenspur.knob.format"
        static let uhd = "lumenspur.knob.uhd"
        static let sixty = "lumenspur.knob.sixty"
        static let sound = "lumenspur.knob.sound"
        static let countdown = "lumenspur.knob.countdown"
        static let firstImport = "lumenspur.knob.firstImport"
        static let vouchers = "lumenspur.knob.vouchers"
        static let longClip = "lumenspur.knob.longClip"
        static let clipCaption = "lumenspur.knob.clipCaption"
    }

    static let countdownChoices = [0, 3, 5, 10]

    init(shelf: UserDefaults) {
        self.shelf = shelf
        format = StillFormat(rawValue: shelf.string(forKey: Memo.format) ?? "") ?? .jpeg
        wantsUHD = shelf.bool(forKey: Memo.uhd)
        sixtyFrames = shelf.bool(forKey: Memo.sixty)
        shutterSound = shelf.object(forKey: Memo.sound) as? Bool ?? true
        countdown = shelf.object(forKey: Memo.countdown) as? Int ?? 3
        firstImportUsed = shelf.bool(forKey: Memo.firstImport)
        vouchers = shelf.integer(forKey: Memo.vouchers)
        longClip = shelf.bool(forKey: Memo.longClip)
        clipCaption = shelf.object(forKey: Memo.clipCaption) as? Bool ?? true
    }

    /// Für Testläufe: frischer Bereich ohne alte Werte.
    static func scratch(named name: String) -> UserDefaults {
        let place = UserDefaults(suiteName: name) ?? .standard
        place.removePersistentDomain(forName: name)
        return place
    }
}
