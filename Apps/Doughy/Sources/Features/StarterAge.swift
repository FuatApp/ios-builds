import Foundation

/// Alters-Anzeige („Herbert · 2 Jahre, 3 Monate"). Pure Zerlegung (testbar),
/// die Lokalisierung baut die View über `localizedDescription`.
enum StarterAge {

    struct Parts: Equatable {
        var years = 0
        var months = 0
        var weeks = 0
        var days = 0
    }

    static func parts(from birthday: Date, to now: Date, calendar: Calendar) -> Parts {
        guard now > birthday else { return Parts() }
        let comps = calendar.dateComponents([.year, .month, .day], from: birthday, to: now)
        var parts = Parts()
        parts.years = comps.year ?? 0
        parts.months = comps.month ?? 0
        let days = comps.day ?? 0
        parts.weeks = days / 7
        parts.days = days % 7
        return parts
    }

    /// „2 Jahre, 3 Monate" / „5 Wochen" / „3 Tage" — die zwei größten Einheiten.
    /// Dynamische Keys → NSLocalizedString (Konvention: kein interpolierter
    /// LocalizedStringKey).
    static func localizedDescription(from birthday: Date, to now: Date,
                                     calendar: Calendar) -> String {
        let parts = parts(from: birthday, to: now, calendar: calendar)

        func unit(_ value: Int, one: String, many: String) -> String? {
            guard value > 0 else { return nil }
            if value == 1 { return NSLocalizedString(one, comment: "") }
            return String(format: NSLocalizedString(many, comment: ""), value)
        }

        let years = unit(parts.years, one: "age.year.one", many: "age.years %lld")
        let months = unit(parts.months, one: "age.month.one", many: "age.months %lld")
        let weeks = unit(parts.weeks, one: "age.week.one", many: "age.weeks %lld")
        let days = unit(parts.days, one: "age.day.one", many: "age.days %lld")

        if let years {
            return [years, months].compactMap { $0 }.joined(separator: ", ")
        }
        if let months {
            return [months, weeks].compactMap { $0 }.joined(separator: ", ")
        }
        if let weeks {
            return [weeks, days].compactMap { $0 }.joined(separator: ", ")
        }
        return days ?? NSLocalizedString("age.today", comment: "")
    }
}
