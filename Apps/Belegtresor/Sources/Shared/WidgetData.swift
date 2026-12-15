import Foundation

/// Schlanke Datenbrücke App → Widget. Liegt im **App-Group**-UserDefaults (kein SwiftData im
/// Widget → robust, kein Schema-Sharing). Diese Datei ist Mitglied beider Targets (App + Widget).
struct WidgetData: Codable, Equatable {
    var nextExpiryName: String?     // Produktname des nächsten Ablaufs (nur nicht-abgelaufene)
    var nextExpiryDate: Date?       // dessen Garantieende
    var activeCount: Int = 0        // aktive + bald ablaufende Garantien

    static let empty = WidgetData()
}

/// Reine Anzeige-Logik für die Resttage-Zeile des Widgets — hier (statt im Widget-Target),
/// damit sie von den App-Unit-Tests abgedeckt ist. Fix zum Meisterwerk-Audit M1: negative
/// Resttage (Timeline lief über das Garantieende hinaus, App nie geöffnet) zeigten vorher
/// für immer „heute" — jetzt eigener Zustand „Abgelaufen".
enum WidgetDaysDisplay: Equatable {
    case expired      // days < 0 → "widget.expired", grau
    case today        // days == 0 → "widget.today"
    case days(Int)    // days > 0 → "widget.days %lld"

    static func state(daysRemaining: Int) -> WidgetDaysDisplay {
        if daysRemaining < 0 { return .expired }
        if daysRemaining == 0 { return .today }
        return .days(daysRemaining)
    }
}

enum SharedStore {
    /// Muss exakt der App-Group-ID in den Entitlements + im Apple Developer Portal entsprechen.
    static let appGroup = "group.de.appsjedewoche.belegtresor"
    static let widgetKind = "BelegtresorWidget"
    private static let key = "widgetData"

    static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    static func save(_ data: WidgetData) {
        guard let defaults, let encoded = try? JSONEncoder().encode(data) else { return }
        defaults.set(encoded, forKey: key)
    }

    static func load() -> WidgetData {
        guard let defaults,
              let raw = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(WidgetData.self, from: raw)
        else { return .empty }
        return decoded
    }
}
