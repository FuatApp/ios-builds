import Foundation

/// Dauer kurz und lokalisiert: „47 min", „1 h", „1 h 12 min" / „47 Min.", „1 Std.", „1 Std. 12 Min.".
/// Mitglied von App und Widget, damit beide exakt dasselbe anzeigen.
enum DurationText {
    struct Units: Equatable {
        var hour: String
        var minute: String

        static let en = Units(hour: "h", minute: "min")
        static let de = Units(hour: "Std.", minute: "Min.")

        /// Richtet sich nach der Sprache, in der die App tatsächlich läuft (nicht nach der Region).
        static var current: Units {
            let language = Bundle.main.preferredLocalizations.first ?? "en"
            return language.hasPrefix("de") ? .de : .en
        }
    }

    /// Angefangene Minuten zählen nicht: 59 s = „0 min" (wie zuvor), negative Werte = 0.
    static func short(_ seconds: TimeInterval, units: Units = .current) -> String {
        let totalMinutes = seconds.isFinite ? Int(max(0, seconds) / 60) : 0
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours == 0 { return "\(minutes) \(units.minute)" }
        if minutes == 0 { return "\(hours) \(units.hour)" }
        return "\(hours) \(units.hour) \(minutes) \(units.minute)"
    }
}
