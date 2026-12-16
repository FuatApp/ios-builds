import Foundation

/// Schlanke Datenbrücke App → Widget. Liegt im **App-Group**-UserDefaults (kein SwiftData im Widget
/// → robust, kein Schema-Sharing). Diese Datei ist Mitglied beider Targets (App + Widget).
struct WidgetData: Codable, Equatable {
    var streak: Int = 0
    var booksThisYear: Int = 0
    var pagesThisYear: Int = 0
    var currentBookTitle: String?
    var currentBookProgress: Double = 0

    static let empty = WidgetData()
}

enum SharedStore {
    /// Muss exakt der App-Group-ID in den Entitlements + im Apple Developer Portal entsprechen.
    static let appGroup = "group.de.appsjedewoche.shelf"
    static let widgetKind = "ShelfWidget"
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
