import Foundation

/// Schlanke Datenbrücke App → Widget. Liegt im **App-Group**-UserDefaults (kein SwiftData im
/// Widget → robust, kein Schema-Sharing). Diese Datei ist Mitglied beider Targets (App + Widget).
struct WidgetData: Codable, Equatable {
    /// Rücklage des aktuellen Monats (germanTariff) bzw. Flat-Rücklage, in Cent.
    var setAsideCents: Int = 0
    /// „Gehört dir" des aktuellen Monats, in Cent.
    var yoursCents: Int = 0
    /// z.B. "Juli 2026" — bereits lokalisiert von der App geschrieben.
    var monthLabel: String = ""
    var currencyCode: String = "EUR"

    static let empty = WidgetData()
}

enum SharedStore {
    /// Muss exakt der App-Group-ID in den Entitlements + im Apple Developer Portal entsprechen.
    static let appGroup = "group.de.appsjedewoche.sideledger"
    static let widgetKind = "SideLedgerWidget"
    private static let key = "widgetData"

    /// Optional — fehlende App Group darf nie crashen (Edge §15.7).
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
