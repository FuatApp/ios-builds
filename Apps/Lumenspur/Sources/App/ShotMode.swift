import Foundation
import LumenCore

/// Die fünf Aufnahmearten. Jede hat ihre Rechenregel, ein Beispielvideo und eine kurze Anleitung.
enum ShotMode: String, CaseIterable, Identifiable, Codable {
    case lightPaint, trails, silk, sparks, rearFlash

    var id: String { rawValue }

    /// Gratis nutzbar: Lichtmalerei und Seidiges Wasser.
    var isFree: Bool { self == .lightPaint || self == .silk }

    /// Rechenregel; Feuerwerk verglüht mit 3 s Halbwertszeit, unabhängig von der Bildrate.
    func law(framesPerSecond fps: Double) -> BlendLaw {
        switch self {
        case .lightPaint, .trails: return .brightest
        case .silk: return .mean
        case .sparks: return .ember(halfLife: 3, framesPerSecond: fps)
        case .rearFlash: return .rearCurtain
        }
    }

    /// Mitgeliefertes Beispielvideo (Resources/Demo, prozedural gerendert, siehe tools/lumenspur_media.py).
    var demoClip: String {
        switch self {
        case .lightPaint: return "writing"
        case .trails: return "trails"
        case .silk: return "silk"
        case .sparks: return "sparks"
        case .rearFlash: return "flash"
        }
    }

    var symbol: String {
        switch self {
        case .lightPaint: return "scribble.variable"
        case .trails: return "car.rear.road.lane"
        case .silk: return "water.waves"
        case .sparks: return "sparkles"
        case .rearFlash: return "bolt.fill"
        }
    }

    var titleKey: String { "mode.\(rawValue).title" }
    var teaserKey: String { "mode.\(rawValue).teaser" }
    var stepKeys: [String] { (1 ... 3).map { "mode.\(rawValue).step\($0)" } }
}

/// Was die Gratisversion darf und was Pro freischaltet (reine Regeln, getestet).
enum AccessRules {
    /// Gratis-Belichtungen enden hier; das Bild wird gesichert, die Pro-Karte erscheint.
    static let freeSeconds: Double = 15

    static func modeOpen(_ mode: ShotMode, pro: Bool) -> Bool { pro || mode.isFree }

    /// Obergrenze der Belichtung in Sekunden (`nil` = unbegrenzt).
    static func secondsCap(pro: Bool) -> Double? { pro ? nil : freeSeconds }

    /// Import aus der Mediathek: Pro, sonst der erste Import gratis oder ein Probe-Gutschein.
    static func importOpen(pro: Bool, firstImportUsed: Bool, vouchers: Int) -> Bool {
        pro || !firstImportUsed || vouchers > 0
    }

    /// Clip „So entstand es“: kurz und mit Schriftzug für alle. Lang oder ohne Schriftzug: Pro oder ein
    /// Probe-Gutschein (freiwilliges Werbevideo).
    static func clipOpen(_ wish: ClipWish, pro: Bool, vouchers: Int) -> Bool { !wish.needsPro || pro || vouchers > 0 }

    /// HEIF mit 10 Bit nur mit Pro; Gratis sichert JPEG.
    static func heifOpen(pro: Bool) -> Bool { pro }

    /// Längste Kante des Stapels: 4K nur mit Pro und wenn gewählt, sonst 1920.
    static func longEdge(pro: Bool, wantsUHD: Bool) -> Int { pro && wantsUHD ? 3840 : 1920 }
}
