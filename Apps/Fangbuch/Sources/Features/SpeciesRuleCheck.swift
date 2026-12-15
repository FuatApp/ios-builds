import Foundation

/// Jährlich wiederkehrender Kalenderpunkt (Monat/Tag, OHNE Jahr) für Schonzeiten.
/// Vergleich rein lexikografisch über (month, day) — bewusst KEINE echte Datums-
/// Arithmetik, damit auch „krumme" Nutzer-Eingaben (z. B. 31.02.) nie crashen.
struct MonthDay: Equatable {
    let month: Int
    let day: Int

    /// nil, wenn eine Komponente fehlt oder außerhalb 1–12 / 1–31 liegt.
    init?(month: Int?, day: Int?) {
        guard let month, let day, (1...12).contains(month), (1...31).contains(day) else {
            return nil
        }
        self.month = month
        self.day = day
    }

    init(_ month: Int, _ day: Int) {
        self.month = month
        self.day = day
    }

    /// Locale-korrekte Kurzform (DE „01.02.", EN „2/1") über ein Referenzdatum.
    func formatted(calendar: Calendar = .current, locale: Locale = .current) -> String {
        var components = DateComponents()
        components.year = 2001   // beliebiges Referenzjahr (kein Schaltjahr)
        components.month = month
        components.day = day
        // Ungültige Nutzer-Kombinationen (z. B. 31.02.) würden beim Normalisieren in den
        // Folgemonat rollen — dann lieber die rohe Schreibweise zeigen.
        guard let date = calendar.date(from: components),
              calendar.component(.month, from: date) == month else {
            return "\(day).\(month)."
        }
        var style = Date.FormatStyle.dateTime.day(.twoDigits).month(.twoDigits)
        style.locale = locale
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }
}

/// Pure Prüf-Repräsentation einer Nutzer-Regel (B3) — SwiftData-frei, testbar.
struct SpeciesRuleInput: Equatable {
    let speciesName: String
    let minLengthCm: Double?
    let closedFrom: MonthDay?
    let closedTo: MonthDay?
}

/// Ergebnis der Regel-Prüfung beim Erfassen: WAS anzeigen und WAS hervorheben.
/// Der Hinweis ist IMMER nicht-blockierend — Fangbuch prüft nur die EIGENEN
/// Angaben des Nutzers, nie amtliche Regeln (§0.1, Review-Sicherheit).
struct SpeciesRuleHint: Equatable {
    let rule: SpeciesRuleInput
    /// Fangdatum liegt im (jährlichen) Schonzeit-Fenster der NUTZER-Regel.
    let closedSeasonActive: Bool
    /// Eingegebene Länge unterschreitet das NUTZER-Mindestmaß.
    let belowMinimumLength: Bool
}

/// Reine Regel-Prüfung (B3).
enum SpeciesRuleCheck {

    /// Erste Regel, deren Art (getrimmt, case-insensitiv) zum Fang passt; nil sonst.
    static func matchingRule(species: String,
                             rules: [SpeciesRuleInput]) -> SpeciesRuleInput? {
        let key = species.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        return rules.first {
            $0.speciesName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key
        }
    }

    /// Liegt `date` im jährlichen Fenster `from…to` (inklusiv)? Das Fenster darf den
    /// Jahreswechsel umschließen (z. B. 01.11.–31.01.).
    static func isInAnnualWindow(_ date: Date, from: MonthDay, to: MonthDay,
                                 calendar: Calendar = .current) -> Bool {
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        let current = (month, day)
        let lower = (from.month, from.day)
        let upper = (to.month, to.day)
        if lower <= upper {
            return current >= lower && current <= upper
        }
        // Fenster über den Jahreswechsel.
        return current >= lower || current <= upper
    }

    /// Hinweis für den Erfassen-Screen: nil ohne passende Regel, sonst Regel-Fakten +
    /// Hervorhebungs-Flags. `lengthCm == nil` (keine Länge eingegeben) hebt nichts hervor.
    static func hint(species: String, date: Date, lengthCm: Double?,
                     rules: [SpeciesRuleInput],
                     calendar: Calendar = .current) -> SpeciesRuleHint? {
        guard let rule = matchingRule(species: species, rules: rules) else { return nil }

        var closedActive = false
        if let from = rule.closedFrom, let to = rule.closedTo {
            closedActive = isInAnnualWindow(date, from: from, to: to, calendar: calendar)
        }

        var belowMinimum = false
        if let minLength = rule.minLengthCm, let lengthCm {
            belowMinimum = lengthCm < minLength - 0.000_1
        }

        return SpeciesRuleHint(rule: rule,
                               closedSeasonActive: closedActive,
                               belowMinimumLength: belowMinimum)
    }
}
