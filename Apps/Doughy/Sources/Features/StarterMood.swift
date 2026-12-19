import Foundation

/// Standort des Starters. Lebt HIER (nicht im Model), weil diese Datei mit dem
/// Widget-Target geteilt wird (project.yml) — nur Foundation, kein SwiftData.
enum StarterLocation: String, Codable, CaseIterable {
    case counter   // Zimmertemperatur: füttern ~alle 12–24 h
    case fridge    // Kühlschrank: ~1× pro Woche

    /// Intervall-Default beim Anlegen/Umzug (editierbar).
    static func defaultIntervalHours(for location: StarterLocation) -> Int {
        switch location {
        case .counter: return 24
        case .fridge: return 168
        }
    }

    var localizedKey: String {
        switch self {
        case .counter: return "location.counter"
        case .fridge: return "location.fridge"
        }
    }
}

/// Stimmungs-Logik des Starters — ehrlich aus dem echten Fütterungszustand abgeleitet.
/// Pure Funktionen (testbar, mit dem Widget geteilt).
enum StarterMood {

    enum Mood: String, Equatable {
        case bubbly     // frisch gefüttert, aktiv
        case content    // zufrieden
        case peckish    // leichter Hunger
        case hungry     // Fütterung fällig
        case starving   // deutlich überzogen
        case sleeping   // Kühlschrank-Modus
        case birthday   // Jahrestag von createdAt

        /// Lokalisierungs-Key als fertiger String (Konvention: kein interpolierter
        /// LocalizedStringKey).
        var localizedKey: String {
            switch self {
            case .bubbly: return "mood.bubbly"
            case .content: return "mood.content"
            case .peckish: return "mood.peckish"
            case .hungry: return "mood.hungry"
            case .starving: return "mood.starving"
            case .sleeping: return "mood.sleeping"
            case .birthday: return "mood.birthday"
            }
        }
    }

    // Anteils-Schwellen der verstrichenen Intervallzeit.
    static let contentThreshold = 0.5
    static let peckishThreshold = 0.8
    static let hungryThreshold = 1.0
    static let starvingThreshold = 1.5
    /// Kühlschrank: erst ab dem Doppelten des Intervalls wird geweckt („hungry").
    static let fridgeHungryFactor = 2.0

    /// Kern-Regel:
    /// - Kühlschrank → `.sleeping`, außer > 2× Intervall überzogen → `.hungry`
    ///   (am Jahrestag wird trotzdem gefeiert, solange er nicht hungrig geweckt wurde).
    /// - Jahrestag von `birthday` (nicht der Anlage-Tag selbst) → `.birthday`,
    ///   aber nur, wenn der Starter nicht `.starving` wäre — Hunger ist ehrlicher als Konfetti.
    /// - Sonst Anteil der verstrichenen Intervallzeit:
    ///   < 50 % bubbly · < 80 % content · < 100 % peckish · < 150 % hungry · sonst starving.
    static func mood(lastFedAt: Date,
                     intervalHours: Int,
                     location: StarterLocation,
                     birthday: Date,
                     now: Date,
                     calendar: Calendar) -> Mood {
        let ratio = elapsedRatio(lastFedAt: lastFedAt, intervalHours: intervalHours, now: now)
        let celebrates = isBirthday(birthday: birthday, now: now, calendar: calendar)

        if location == .fridge {
            if ratio > fridgeHungryFactor { return .hungry }
            return celebrates ? .birthday : .sleeping
        }

        if celebrates, ratio < starvingThreshold { return .birthday }

        switch ratio {
        case ..<contentThreshold: return .bubbly
        case ..<peckishThreshold: return .content
        case ..<hungryThreshold: return .peckish
        case ..<starvingThreshold: return .hungry
        default: return .starving
        }
    }

    /// 0–100: 100 direkt nach der Fütterung, 0 ab dem 1,5-fachen des Intervalls.
    /// Steuert den Teig-Füllstand im Glas.
    static func healthPercent(lastFedAt: Date, intervalHours: Int, now: Date) -> Int {
        let ratio = elapsedRatio(lastFedAt: lastFedAt, intervalHours: intervalHours, now: now)
        let health = (starvingThreshold - ratio) / starvingThreshold * 100
        return max(0, min(100, Int(health.rounded())))
    }

    /// Nächster Fütterungs-Zeitpunkt (lastFedAt + Intervall).
    static func nextFeedDate(lastFedAt: Date, intervalHours: Int) -> Date {
        lastFedAt.addingTimeInterval(TimeInterval(intervalHours) * 3_600)
    }

    /// Anteil der verstrichenen Intervallzeit (1.0 = Fütterung exakt fällig).
    static func elapsedRatio(lastFedAt: Date, intervalHours: Int, now: Date) -> Double {
        guard intervalHours > 0 else { return 0 }
        let elapsed = now.timeIntervalSince(lastFedAt)
        guard elapsed > 0 else { return 0 }
        return elapsed / (TimeInterval(intervalHours) * 3_600)
    }

    /// Jahrestag: gleicher Tag + Monat wie `birthday`, aber nicht der Anlage-Tag selbst.
    /// 29.02.-Geburtstage feiern in Nicht-Schaltjahren am 01.03. (calendar-robust gelöst:
    /// Vergleich über das nächste Jubiläumsdatum, nicht über Tag/Monat-Gleichheit).
    static func isBirthday(birthday: Date, now: Date, calendar: Calendar) -> Bool {
        guard now > birthday, !calendar.isDate(now, inSameDayAs: birthday) else { return false }
        let comps = calendar.dateComponents([.month, .day], from: birthday)
        guard let anniversary = calendar.nextDate(after: calendar.startOfDay(for: now).addingTimeInterval(-1),
                                                  matching: comps,
                                                  matchingPolicy: .nextTime) else { return false }
        return calendar.isDate(now, inSameDayAs: anniversary)
    }
}
