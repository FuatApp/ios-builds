import Foundation

/// Mondphase, offline berechnet (B4) — mittlere synodische Periode ab der
/// Referenz-Neumond-Epoche 2000-01-06 18:14 UTC. Genauigkeit ±1 Tag, für die
/// 8er-Bucket-Anzeige mehr als ausreichend (verifiziert gegen Finsternis-Daten:
/// 08.04.2024 Sonnenfinsternis → Neumond, 28.09.2015 Mondfinsternis → Vollmond).
enum MoonPhase: String, CaseIterable {
    case newMoon
    case waxingCrescent
    case firstQuarter
    case waxingGibbous
    case fullMoon
    case waningGibbous
    case lastQuarter
    case waningCrescent

    /// Referenz-Neumond als Unix-Epoche (2000-01-06 18:14 UTC).
    private static let referenceNewMoon: TimeInterval = 947_182_440
    /// Mittlere synodische Periode in Sekunden.
    private static let synodicPeriod: TimeInterval = 29.530_588_67 * 86_400

    /// Phase am gegebenen Zeitpunkt. Rein arithmetisch, kein Kalender nötig
    /// (die Phase ist ein physikalischer Zeitpunkt, keine Kalenderfrage).
    static func phase(for date: Date) -> MoonPhase {
        let elapsed = date.timeIntervalSince1970 - referenceNewMoon
        // Sauberer Modulo auch für Daten vor der Referenz-Epoche.
        var age = elapsed.truncatingRemainder(dividingBy: synodicPeriod)
        if age < 0 { age += synodicPeriod }
        let fraction = age / synodicPeriod
        let index = Int((fraction * 8).rounded()) % 8
        return MoonPhase.allCases[index]
    }

    var systemImage: String {
        switch self {
        case .newMoon: return "moonphase.new.moon"
        case .waxingCrescent: return "moonphase.waxing.crescent"
        case .firstQuarter: return "moonphase.first.quarter"
        case .waxingGibbous: return "moonphase.waxing.gibbous"
        case .fullMoon: return "moonphase.full.moon"
        case .waningGibbous: return "moonphase.waning.gibbous"
        case .lastQuarter: return "moonphase.last.quarter"
        case .waningCrescent: return "moonphase.waning.crescent"
        }
    }

    /// Lokalisierungs-Key als fertiger String (Konvention: LocalizedStringKey nie
    /// per Literal-Interpolation bauen).
    var localizedKey: String {
        switch self {
        case .newMoon: return "moon.newMoon"
        case .waxingCrescent: return "moon.waxingCrescent"
        case .firstQuarter: return "moon.firstQuarter"
        case .waxingGibbous: return "moon.waxingGibbous"
        case .fullMoon: return "moon.fullMoon"
        case .waningGibbous: return "moon.waningGibbous"
        case .lastQuarter: return "moon.lastQuarter"
        case .waningCrescent: return "moon.waningCrescent"
        }
    }
}
