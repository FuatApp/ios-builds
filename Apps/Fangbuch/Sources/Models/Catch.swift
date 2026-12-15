import Foundation
import SwiftData

/// Manuell gewähltes Wetter beim Fang (§4.1) — KEIN WeatherKit, keine Auto-Daten.
enum WeatherCondition: String, Codable, CaseIterable {
    case sunny
    case partlyCloudy
    case cloudy
    case rain
    case storm
    case snow

    var systemImage: String {
        switch self {
        case .sunny: return "sun.max.fill"
        case .partlyCloudy: return "cloud.sun.fill"
        case .cloudy: return "cloud.fill"
        case .rain: return "cloud.rain.fill"
        case .storm: return "cloud.bolt.fill"
        case .snow: return "snowflake"
        }
    }

    /// Lokalisierungs-Key als fertiger String (Konvention: LocalizedStringKey nie
    /// per Literal-Interpolation bauen).
    var localizedKey: String {
        switch self {
        case .sunny: return "weather.sunny"
        case .partlyCloudy: return "weather.partlyCloudy"
        case .cloudy: return "weather.cloudy"
        case .rain: return "weather.rain"
        case .storm: return "weather.storm"
        case .snow: return "weather.snow"
        }
    }
}

/// Ein Fang-Eintrag (§4.1). „3 Rotaugen" = EIN Eintrag mit `count == 3`.
@Model
final class Catch {
    @Attribute(.unique) var id: UUID
    /// Pflicht. Freitext + Schnellauswahl-Chips (reine UI-Vorschläge, kein eigenes Modell).
    var speciesName: String
    /// 1–99 (Stepper).
    var count: Int
    /// Fangdatum inkl. Uhrzeit (DatePicker ≤ jetzt).
    var date: Date
    /// Optional, 1–350 cm.
    var lengthCm: Double?
    /// Optional, intern IMMER Gramm (1–200 000), Eingabe in g ODER kg (§5.5).
    var weightGrams: Int?
    /// Optional, Freitext + Chips der zuletzt verwendeten Köder.
    var bait: String?
    /// Optional, max. 300 Zeichen (UI-seitig begrenzt).
    var notes: String?
    /// JPEG ≤ 1 MB, max. 1280 px lange Kante (beim Speichern verkleinert). Foto = Pro (§8).
    @Attribute(.externalStorage) var photoData: Data?
    /// `WeatherCondition`-RawValue — rein manuelle Auswahl.
    var weatherRaw: String?
    /// Optional, −20…45 °C (Stepper).
    var airTempCelsius: Int?
    /// Stabile Zweitsortierung.
    var createdAt: Date
    /// Pflicht in der UI (Speichern erst mit Gewässer); inverse zu `Water.catches`.
    var water: Water?
    /// Optionaler Ausflug (B1) — wird beim Speichern automatisch zugeordnet
    /// (gleicher Kalendertag + gleiches Gewässer). NEU + optional = migrationssicher.
    var trip: Trip?

    init(id: UUID = UUID(),
         speciesName: String,
         count: Int = 1,
         date: Date = .now,
         lengthCm: Double? = nil,
         weightGrams: Int? = nil,
         bait: String? = nil,
         notes: String? = nil,
         photoData: Data? = nil,
         weatherRaw: String? = nil,
         airTempCelsius: Int? = nil,
         createdAt: Date = .now,
         water: Water? = nil,
         trip: Trip? = nil) {
        self.id = id
        self.speciesName = speciesName
        self.count = count
        self.date = date
        self.lengthCm = lengthCm
        self.weightGrams = weightGrams
        self.bait = bait
        self.notes = notes
        self.photoData = photoData
        self.weatherRaw = weatherRaw
        self.airTempCelsius = airTempCelsius
        self.createdAt = createdAt
        self.water = water
        self.trip = trip
    }

    var weather: WeatherCondition? {
        get { weatherRaw.flatMap(WeatherCondition.init(rawValue:)) }
        set { weatherRaw = newValue?.rawValue }
    }
}
