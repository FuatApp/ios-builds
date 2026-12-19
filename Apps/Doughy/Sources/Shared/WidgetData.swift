import Foundation

/// Schlanke Datenbrücke App → Widget. Liegt im **App-Group**-UserDefaults (kein SwiftData
/// im Widget → robust, kein Schema-Sharing). Diese Datei ist Mitglied beider Targets;
/// das Widget rechnet die Stimmung selbst über den ebenfalls geteilten `StarterMood`-Code.
struct WidgetData: Codable, Equatable {
    var name: String?          // nil = kein (aktiver) Starter → Empty-State
    var lastFedAt: Date?
    var intervalHours: Int = 24
    var locationRaw: String = StarterLocation.counter.rawValue
    var birthday: Date?
    var jarStyleRaw: String = "classic"

    static let empty = WidgetData()

    var location: StarterLocation {
        StarterLocation(rawValue: locationRaw) ?? .counter
    }

    /// Stimmung zum Zeitpunkt `date` (Timeline-Einträge rechnen in die Zukunft).
    func mood(at date: Date, calendar: Calendar = .current) -> StarterMood.Mood? {
        guard let lastFedAt, let birthday else { return nil }
        return StarterMood.mood(lastFedAt: lastFedAt, intervalHours: intervalHours,
                                location: location, birthday: birthday,
                                now: date, calendar: calendar)
    }

    func nextFeedDate() -> Date? {
        guard let lastFedAt else { return nil }
        return StarterMood.nextFeedDate(lastFedAt: lastFedAt, intervalHours: intervalHours)
    }

    /// Zeitpunkte, an denen die Stimmung kippt (für Widget-Timeline-Einträge):
    /// 50 % / 80 % / 100 % / 150 % des Intervalls (+ 200 % im Kühlschrank).
    func moodTransitionDates(after date: Date) -> [Date] {
        guard let lastFedAt else { return [] }
        let interval = TimeInterval(intervalHours) * 3_600
        var fractions = [StarterMood.contentThreshold, StarterMood.peckishThreshold,
                         StarterMood.hungryThreshold, StarterMood.starvingThreshold]
        if location == .fridge { fractions.append(StarterMood.fridgeHungryFactor) }
        return fractions
            .map { lastFedAt.addingTimeInterval(interval * $0) }
            .filter { $0 > date }
            .sorted()
    }
}

enum SharedStore {
    /// Muss exakt der App-Group-ID in den Entitlements + im Apple Developer Portal entsprechen.
    static let appGroup = "group.de.appsjedewoche.doughy"
    static let widgetKind = "DoughyWidget"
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
