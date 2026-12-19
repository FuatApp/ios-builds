import Foundation
import CoreGraphics
import ActivityKit

// Gemeinsamer Kern: Mitglied von App UND Widget-Extension (project.yml: Ordner `Shared`).
// Alles, was das Widget anzeigt, liegt hier als Codable im App-Group-Container.
// Das iPhone ist im Auto meist gesperrt → nur Daten, die nach dem ersten Entsperren
// lesbar sind (UserDefaults der App Group; Fotos mit completeUntilFirstUserAuthentication).

enum AppGroup {
    /// Muss exakt der App-Group-ID in beiden Entitlements + im Developer Portal entsprechen.
    static let id = "group.de.appsjedewoche.abfahrt"
}

/// Widget-Kinds. Die App lädt per `WidgetCenter.shared.reloadTimelines(ofKind:)` gezielt neu.
enum WidgetKind {
    static let clock = "DashClock"
    static let photo = "DashPhoto"
    static let parking = "DashParking"
    static let trips = "DashTrips"
    static let weather = "DashWeather"
    static let countdown = "DashCountdown"

    static let all = [clock, photo, parking, trips, weather, countdown]
    /// Gratis nutzbar; alle anderen brauchen Pro (Widget zeigt sonst einen ehrlichen Hinweis).
    static let free: Set<String> = [clock, photo, parking]
}

// MARK: - Modelle

struct Coordinate: Codable, Equatable {
    var latitude: Double
    var longitude: Double

    /// Für WeatherKit auf ~1 km gerundet (Datenschutz: so steht es auch im Privacy Label).
    var rounded: Coordinate {
        Coordinate(latitude: (latitude * 100).rounded() / 100,
                   longitude: (longitude * 100).rounded() / 100)
    }
}

/// Wo und seit wann geparkt. `coordinate == nil` = Fahrtende erkannt, aber Standort
/// konnte im Hintergrund nicht gelesen werden → Widget zeigt „Tippen, um Parkplatz zu sichern".
struct ParkSpot: Codable, Equatable {
    var parkedAt: Date
    var coordinate: Coordinate?
    var placeName: String?
    var accuracyMeters: Double?

    var needsLocation: Bool { coordinate == nil }
}

enum TripSource: String, Codable {
    case shortcut   // Kurzbefehle-Automation „CarPlay verbunden/getrennt"
    case motion     // CoreMotion `automotive` (nachträglich beim App-Start eingelesen)
    case manual     // Knopf in der App
}

struct Trip: Codable, Equatable, Identifiable {
    var id: UUID
    var start: Date
    var end: Date?
    var source: TripSource

    var isOpen: Bool { end == nil }

    func duration(until now: Date) -> TimeInterval {
        max(0, (end ?? now).timeIntervalSince(start))
    }
}

struct WeatherSnapshot: Codable, Equatable {
    var temperatureCelsius: Double
    /// SF-Symbol-Name aus WeatherKit (`CurrentWeather.symbolName`).
    var symbolName: String
    /// Lokalisierte Kurzbeschreibung zum Zeitpunkt des Abrufs (z. B. „Leichter Regen").
    var conditionText: String
    var fetchedAt: Date
    var coordinate: Coordinate

    /// Älter als 3 h → Widget kennzeichnet den Wert als veraltet statt ihn als „jetzt" auszugeben.
    func isStale(at now: Date) -> Bool { now.timeIntervalSince(fetchedAt) > 3 * 3_600 }
}

struct Countdown: Codable, Equatable {
    var title: String
    var date: Date

    /// Ganze Kalendertage bis zum Ziel (0 = heute, negativ = vorbei).
    func daysLeft(from now: Date, calendar: Calendar = .current) -> Int {
        let a = calendar.startOfDay(for: now)
        let b = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: a, to: b).day ?? 0
    }
}

enum ClockStyle: String, Codable, CaseIterable {
    case system, h24, h12
}

enum SoundSet: String, Codable, CaseIterable {
    case classic, autumn, winter, soft, spring, night

    var greetingFile: String {
        switch self {
        case .classic: return "greet_classic"
        case .autumn: return "greet_autumn"
        case .winter: return "greet_winter"
        case .soft: return "chime_soft"
        case .spring: return "greet_spring"
        case .night: return "greet_night"
        }
    }

    var arrivalFile: String {
        switch self {
        case .classic: return "arrive_classic"
        case .autumn: return "arrive_autumn"
        case .winter: return "arrive_winter"
        case .soft: return "chime_soft"
        case .spring: return "arrive_spring"
        case .night: return "arrive_night"
        }
    }

    /// Gratis gibt es genau ein Set.
    var isFree: Bool { self == .classic }
}

struct Settings: Codable, Equatable {
    var clockStyle: ClockStyle = .system
    var greetingSoundOn: Bool = false
    var arrivalSoundOn: Bool = false
    var soundSet: SoundSet = .classic
    var liveActivityOn: Bool = true
    /// Wechselintervall der Foto-Rotation in Minuten (Pro).
    var photoRotationMinutes: Int = 60

    init() {}

    // Tolerant dekodieren: ein später ergänztes Feld darf gespeicherte Einstellungen nicht verwerfen.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        clockStyle = (try? c.decodeIfPresent(ClockStyle.self, forKey: .clockStyle)) ?? d.clockStyle
        greetingSoundOn = (try? c.decodeIfPresent(Bool.self, forKey: .greetingSoundOn)) ?? d.greetingSoundOn
        arrivalSoundOn = (try? c.decodeIfPresent(Bool.self, forKey: .arrivalSoundOn)) ?? d.arrivalSoundOn
        soundSet = (try? c.decodeIfPresent(SoundSet.self, forKey: .soundSet)) ?? d.soundSet
        liveActivityOn = (try? c.decodeIfPresent(Bool.self, forKey: .liveActivityOn)) ?? d.liveActivityOn
        photoRotationMinutes = (try? c.decodeIfPresent(Int.self, forKey: .photoRotationMinutes)) ?? d.photoRotationMinutes
    }
}

// MARK: - Fahrtenbuch (rein, testbar)

/// Regeln für doppelte/verspätete Aufrufe der Kurzbefehle-Automationen. Bewusst als reiner
/// Werttyp, damit Unit-Tests jede Reihenfolge durchspielen können.
struct TripLog: Codable, Equatable {
    var trips: [Trip] = []

    /// Offene Fahrt älter als das gilt als vergessen (Ende nie gemeldet) und wird verworfen.
    static let staleOpenTrip: TimeInterval = 12 * 3_600
    /// Fahrten kürzer als das (Start → Ende) zählen nicht (Kurzverbindung beim Einsteigen).
    static let minimumTrip: TimeInterval = 60
    /// Aufbewahrung.
    static let retentionDays = 60

    var openTrip: Trip? { trips.last(where: { $0.isOpen }) }

    /// Liefert die (neue oder bestehende) offene Fahrt.
    @discardableResult
    mutating func begin(at now: Date, source: TripSource) -> Trip {
        if let open = openTrip, let idx = trips.firstIndex(of: open) {
            let age = now.timeIntervalSince(open.start)
            if age >= 0 && age < Self.staleOpenTrip {
                // Doppel- oder Wiederholungsauslösung während einer laufenden Fahrt
                // (z. B. CarPlay kurz getrennt und wieder verbunden): dieselbe Fahrt behalten.
                return open
            }
            trips.remove(at: idx) // vergessene Fahrt ohne Ende: verwerfen statt 12 h zu zählen
        }
        let trip = Trip(id: UUID(), start: now, end: nil, source: source)
        trips.append(trip)
        prune(now: now)
        return trip
    }

    /// Schließt die offene Fahrt. Ohne offene Fahrt (Ende kam doppelt / Start fehlte) → nil.
    @discardableResult
    mutating func end(at now: Date) -> Trip? {
        guard let open = openTrip, let idx = trips.firstIndex(of: open) else { return nil }
        let duration = now.timeIntervalSince(open.start)
        if duration < Self.minimumTrip || duration > Self.staleOpenTrip {
            trips.remove(at: idx)
            return nil
        }
        trips[idx].end = now
        return trips[idx]
    }

    /// Fahrten aus CoreMotion übernehmen, ohne Überschneidungen mit vorhandenen zu doppeln.
    mutating func mergeMotion(_ segments: [(start: Date, end: Date)], now: Date) {
        for seg in segments where seg.end.timeIntervalSince(seg.start) >= Self.minimumTrip {
            let overlaps = trips.contains { t in
                let tEnd = t.end ?? now
                return t.start < seg.end && seg.start < tEnd
            }
            if !overlaps {
                trips.append(Trip(id: UUID(), start: seg.start, end: seg.end, source: .motion))
            }
        }
        trips.sort { $0.start < $1.start }
        prune(now: now)
    }

    mutating func prune(now: Date, calendar: Calendar = .current) {
        guard let cutoff = calendar.date(byAdding: .day, value: -Self.retentionDays, to: now) else { return }
        trips.removeAll { ($0.end ?? $0.start) < cutoff }
    }

    struct DaySummary: Equatable {
        var count: Int
        var duration: TimeInterval
    }

    /// Fahrten, die am Tag von `day` begonnen haben (laufende Fahrt zählt bis `now`).
    func summary(for day: Date, now: Date, calendar: Calendar = .current) -> DaySummary {
        let todays = trips.filter { calendar.isDate($0.start, inSameDayAs: day) }
        return DaySummary(count: todays.count,
                          duration: todays.reduce(0) { $0 + $1.duration(until: now) })
    }

    /// Die letzten 7 Tage (ältester zuerst) für den Wochen-Rückblick.
    func week(endingOn now: Date, calendar: Calendar = .current) -> [(day: Date, summary: DaySummary)] {
        let today = calendar.startOfDay(for: now)
        return (0..<7).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return (day, summary(for: day, now: now, calendar: calendar))
        }
    }
}

// MARK: - App-Group-Speicher

/// Schlanker Schlüssel-Wert-Speicher im App-Group-UserDefaults (JSON je Schlüssel).
/// Tests übergeben eine eigene UserDefaults-Suite.
final class SharedStore {
    static let shared = SharedStore(defaults: UserDefaults(suiteName: AppGroup.id) ?? .standard)

    let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    private enum Key {
        static let park = "parkSpot"
        static let trips = "tripLog"
        static let weather = "weather"
        static let lastLocation = "lastLocation"
        static let countdown = "countdown"
        static let settings = "settings"
        static let isPro = "isPro"
        static let photos = "photoFiles"
        static let widgetSeen = "widgetSeen"
        static let designs = "widgetDesigns"
    }

    private func get<T: Decodable>(_ key: String, as: T.Type) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func set<T: Encodable>(_ value: T?, _ key: String) {
        if let value, let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    var parkSpot: ParkSpot? {
        get { get(Key.park, as: ParkSpot.self) }
        set { set(newValue, Key.park) }
    }

    var tripLog: TripLog {
        get { get(Key.trips, as: TripLog.self) ?? TripLog() }
        set { set(newValue, Key.trips) }
    }

    var weather: WeatherSnapshot? {
        get { get(Key.weather, as: WeatherSnapshot.self) }
        set { set(newValue, Key.weather) }
    }

    /// Letzter bekannter (gerundeter) Standort — das Widget holt damit selbst Wetter nach.
    var lastLocation: Coordinate? {
        get { get(Key.lastLocation, as: Coordinate.self) }
        set { set(newValue?.rounded, Key.lastLocation) }
    }

    var countdown: Countdown? {
        get { get(Key.countdown, as: Countdown.self) }
        set { set(newValue, Key.countdown) }
    }

    var settings: Settings {
        get { get(Key.settings, as: Settings.self) ?? Settings() }
        set { set(newValue, Key.settings) }
    }

    /// Spiegel des StoreKit-Status, damit das Widget ohne StoreKit-Abfrage entscheiden kann.
    /// Quelle der Wahrheit bleibt `Transaction.currentEntitlements` in der App.
    var isPro: Bool {
        get { defaults.bool(forKey: Key.isPro) }
        set { defaults.set(newValue, forKey: Key.isPro) }
    }

    /// Dateinamen der Widget-Fotos (Reihenfolge = Rotation). Dateien: `PhotoFiles.directory`.
    var photoFiles: [String] {
        get { defaults.stringArray(forKey: Key.photos) ?? [] }
        set { defaults.set(newValue, forKey: Key.photos) }
    }

    /// Widget-Studio: gespeicherte Entwürfe + Cockpit-Auswahl.
    var designBook: WidgetDesignBook {
        get { get(Key.designs, as: WidgetDesignBook.self) ?? WidgetDesignBook() }
        set { set(newValue, Key.designs) }
    }

    /// Was das Widget zeichnet: gespeicherter Entwurf, durch die Pro-Grenze geschickt.
    func resolvedDesign(kind: String) -> WidgetDesign {
        DesignGate.resolved(designBook.design(for: kind), kind: kind, isPro: isPro)
    }

    /// Wann das Widget einer Art zuletzt eine Timeline geliefert hat (Einrichtungs-Check).
    /// Ehrlich: belegt „Widget ist irgendwo platziert und aktiv", nicht „im Auto gezeichnet".
    func widgetSeen(kind: String) -> Date? {
        (defaults.dictionary(forKey: Key.widgetSeen) as? [String: Date])?[kind]
    }

    func markWidgetSeen(kind: String, at date: Date = Date()) {
        var all = (defaults.dictionary(forKey: Key.widgetSeen) as? [String: Date]) ?? [:]
        all[kind] = date
        defaults.set(all, forKey: Key.widgetSeen)
    }
}

// MARK: - Fotos im App-Group-Container

enum PhotoFiles {
    /// Maximale Kantenlänge beim Speichern (Widget-Speicherlimit, CarPlay-Auflösung reicht).
    static let maxPixel: CGFloat = 900
    static let freeLimit = 1
    static let proLimit = 12

    static var directory: URL? {
        #if targetEnvironment(simulator)
        // CI-Simulator ohne Signing hat keinen App-Group-Container: Screenshots brauchen trotzdem Fotos.
        let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        #else
        let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)
        #endif
        guard let base = container else {
            return nil
        }
        let dir = base.appendingPathComponent("Photos", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(
                at: dir, withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        }
        return dir
    }

    static func url(for name: String) -> URL? {
        directory?.appendingPathComponent(name)
    }

    /// Welches Foto zum Zeitpunkt `date` an der Reihe ist (Rotation nach Intervall, Pro).
    static func index(at date: Date, count: Int, rotationMinutes: Int) -> Int {
        guard count > 1, rotationMinutes > 0 else { return 0 }
        let slot = Int(date.timeIntervalSince1970 / Double(rotationMinutes * 60))
        return ((slot % count) + count) % count
    }
}

// MARK: - Live Activity „Fahrt läuft" (erscheint auch im CarPlay-Dashboard, nicht interaktiv)

struct TripActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var startedAt: Date
        var temperatureCelsius: Double?
        var weatherSymbol: String?
        var countdownTitle: String?
        var countdownDays: Int?
    }

    var tripID: UUID
}

// MARK: - Launch-Flags (CI)

enum LaunchFlags {
    private static let arguments = ProcessInfo.processInfo.arguments
    /// UI-Smoke-Tests: Demo-Daten, keine Berechtigungsdialoge, kein StoreKit-Netz.
    static let uiTesting = arguments.contains("-uitest")
    /// Store-Screenshots: Demo-Daten + Pro aktiv.
    static let screenshots = arguments.contains("-uiScreenshots")
    static var isAutomation: Bool { uiTesting || screenshots }
}
