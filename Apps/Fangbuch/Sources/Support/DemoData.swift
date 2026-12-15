import Foundation
import SwiftData
import UIKit

/// Demo-Inhalte für Store-Screenshots. Wird NUR mit dem Launch-Argument
/// `-uiScreenshots` befüllt (Screenshot-CI) — nie im normalen Betrieb.
/// Fotos sind GENERIERTE Platzhalter-JPEGs — die Kamera wird im Simulator NIE geöffnet.
@MainActor
enum DemoData {

    static func seedIfRequested(into container: ModelContainer) {
        guard CommandLine.arguments.contains("-uiScreenshots") else { return }
        let context = container.mainContext
        let existing = (try? context.fetchCount(FetchDescriptor<Water>())) ?? 0
        guard existing == 0 else { return }

        let cal = Calendar.current

        // ----- Gewässer (inkl. „Meine Regeln"-Notizen für den Detail-Screenshot) -----
        let vereinssee = Water(
            name: "Vereinssee Erft",
            rulesNotes: "Hecht: Schonzeit 15.02.–30.04., Mindestmaß 50 cm. "
                + "Zander: 01.04.–31.05., 45 cm. Max. 2 Edelfische pro Tag (laut Gewässerordnung 2026).",
            notes: "Parkplatz am Vereinsheim, Nachtangeln nur Fr/Sa.")
        let baggersee = Water(
            name: "Baggersee Grüntal",
            rulesNotes: "Karpfen zurücksetzen über 70 cm — Vereinsbeschluss.",
            notes: "Zugang über den Feldweg, Boote verboten.")
        let kanal = Water(name: "Rhein-Kanal Nord", notes: "Buhnenfeld 12–14, starke Strömung.")
        context.insert(vereinssee)
        context.insert(baggersee)
        context.insert(kanal)

        // ----- Strukturierte NUTZER-Regeln (B3) für den Gewässer-Detail-Screenshot -----
        let demoRules = [
            SpeciesRule(speciesName: "Hecht", minLengthCm: 50,
                        closedFromMonth: 2, closedFromDay: 15,
                        closedToMonth: 4, closedToDay: 30, water: vereinssee),
            SpeciesRule(speciesName: "Zander", minLengthCm: 45,
                        closedFromMonth: 4, closedFromDay: 1,
                        closedToMonth: 5, closedToDay: 31, water: vereinssee),
            SpeciesRule(speciesName: "Karpfen", minLengthCm: nil,
                        note: "Zurücksetzen über 70 cm — Vereinsbeschluss.",
                        water: baggersee)
        ]
        for rule in demoRules { context.insert(rule) }

        /// Fang vor `daysAgo` Tagen um `hour` Uhr.
        func entry(_ species: String, count: Int = 1, daysAgo: Int, hour: Int = 7,
                   length: Double? = nil, grams: Int? = nil, bait: String? = nil,
                   water: Water, weather: WeatherCondition? = nil, temp: Int? = nil,
                   photoHue: CGFloat? = nil, notes: String? = nil) -> Catch {
            let day = cal.startOfDay(for: cal.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now)
            let date = cal.date(byAdding: .hour, value: hour, to: day) ?? day
            return Catch(speciesName: species, count: count, date: date,
                         lengthCm: length, weightGrams: grams, bait: bait, notes: notes,
                         photoData: photoHue.flatMap(placeholderJPEG(hue:)),
                         weatherRaw: weather?.rawValue, airTempCelsius: temp,
                         createdAt: date, water: water)
        }

        // ----- Eine glaubwürdige Saison (~20 Fänge, Frühjahr → Winter) -----
        let catches: [Catch] = [
            entry("Hecht", daysAgo: 2, hour: 6, length: 84.0, grams: 5_200,
                  bait: "Gummifisch", water: vereinssee, weather: .partlyCloudy, temp: 9,
                  photoHue: 0.58, notes: "Am Schilfgürtel, erster Wurf."),
            entry("Zander", daysAgo: 5, hour: 21, length: 58.5, grams: 2_100,
                  bait: "Gummifisch", water: kanal, weather: .cloudy, temp: 11, photoHue: 0.55),
            entry("Barsch", count: 3, daysAgo: 9, hour: 17, length: 31.0,
                  bait: "Spinner", water: kanal, weather: .sunny, temp: 16),
            entry("Karpfen", daysAgo: 14, hour: 5, length: 72.0, grams: 8_400,
                  bait: "Boilie", water: baggersee, weather: .rain, temp: 12,
                  photoHue: 0.32, notes: "Nach 40 Minuten Drill."),
            entry("Rotauge", count: 8, daysAgo: 18, hour: 8, bait: "Made",
                  water: vereinssee, weather: .sunny, temp: 19),
            entry("Schleie", daysAgo: 24, hour: 6, length: 44.5, grams: 1_450,
                  bait: "Wurm", water: vereinssee, weather: .partlyCloudy, temp: 17,
                  photoHue: 0.42),
            entry("Hecht", daysAgo: 31, hour: 19, length: 66.0, grams: 2_700,
                  bait: "Wobbler", water: vereinssee, weather: .cloudy, temp: 14),
            entry("Brachse", count: 4, daysAgo: 38, hour: 7, bait: "Made",
                  water: baggersee, weather: .rain, temp: 13),
            entry("Barsch", count: 2, daysAgo: 45, hour: 18, length: 27.5,
                  bait: "Wurm", water: vereinssee, weather: .sunny, temp: 22),
            entry("Wels", daysAgo: 52, hour: 23, length: 118.0, grams: 11_900,
                  bait: "Tauwurm", water: kanal, weather: .storm, temp: 18,
                  photoHue: 0.08, notes: "Nachtansitz an der Buhne 13."),
            entry("Zander", daysAgo: 59, hour: 22, length: 52.0, grams: 1_600,
                  bait: "Gummifisch", water: kanal, weather: .cloudy, temp: 16),
            entry("Karpfen", daysAgo: 66, hour: 6, length: 65.5, grams: 6_100,
                  bait: "Boilie", water: baggersee, weather: .partlyCloudy, temp: 20,
                  photoHue: 0.30),
            entry("Rotauge", count: 6, daysAgo: 73, hour: 9, bait: "Made",
                  water: vereinssee, weather: .sunny, temp: 24),
            entry("Aal", daysAgo: 80, hour: 22, length: 71.0, grams: 850,
                  bait: "Tauwurm", water: vereinssee, weather: .cloudy, temp: 19),
            entry("Forelle", count: 2, daysAgo: 94, hour: 8, length: 38.0, grams: 700,
                  bait: "Spinner", water: baggersee, weather: .partlyCloudy, temp: 15,
                  photoHue: 0.48),
            entry("Hecht", daysAgo: 108, hour: 7, length: 59.0, grams: 1_900,
                  bait: "Blinker", water: vereinssee, weather: .rain, temp: 10),
            entry("Barsch", count: 5, daysAgo: 122, hour: 16, bait: "Spinner",
                  water: kanal, weather: .sunny, temp: 18),
            entry("Döbel", daysAgo: 141, hour: 12, length: 48.0, grams: 1_300,
                  bait: "Brotflocke", water: kanal, weather: .sunny, temp: 21),
            entry("Zander", daysAgo: 163, hour: 21, length: 61.5, grams: 2_400,
                  bait: "Gummifisch", water: kanal, weather: .cloudy, temp: 12,
                  photoHue: 0.55),
            entry("Rotauge", count: 10, daysAgo: 186, hour: 8, bait: "Made",
                  water: vereinssee, weather: .partlyCloudy, temp: 8),
            entry("Hecht", daysAgo: 214, hour: 9, length: 74.5, grams: 3_800,
                  bait: "Köderfisch", water: vereinssee, weather: .snow, temp: 1,
                  photoHue: 0.60),
        ]
        for entry in catches { context.insert(entry) }

        // ----- Ausflüge (B1): Erfolgstage passend zu den Fängen + echte Schneidertage -----
        func trip(daysAgo: Int, hour: Int = 5, duration: Int? = nil, water: Water) -> Trip {
            let day = cal.startOfDay(for: cal.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now)
            let date = cal.date(byAdding: .hour, value: hour, to: day) ?? day
            return Trip(date: date, durationMinutes: duration, createdAt: date, water: water)
        }
        let trips: [Trip] = [
            trip(daysAgo: 2, hour: 5, duration: 240, water: vereinssee),
            trip(daysAgo: 5, hour: 20, duration: 180, water: kanal),
            trip(daysAgo: 7, hour: 6, duration: 300, water: vereinssee),    // Schneidertag
            trip(daysAgo: 14, hour: 4, duration: 480, water: baggersee),
            trip(daysAgo: 18, hour: 7, duration: 210, water: vereinssee),
            trip(daysAgo: 27, hour: 17, duration: 150, water: kanal),       // Schneidertag
            trip(daysAgo: 31, hour: 18, duration: 180, water: vereinssee),
            trip(daysAgo: 45, hour: 17, water: vereinssee),
            trip(daysAgo: 52, hour: 21, duration: 420, water: kanal),
            trip(daysAgo: 66, hour: 5, duration: 360, water: baggersee),
            trip(daysAgo: 88, hour: 6, duration: 240, water: baggersee)     // Schneidertag
        ]
        for tripEntry in trips { context.insert(tripEntry) }

        // Fänge automatisch den Trips zuordnen (gleiche Logik wie beim Speichern).
        for entry in catches {
            if let water = entry.water,
               let match = water.trips.first(where: {
                   cal.isDate($0.date, inSameDayAs: entry.date)
               }) {
                entry.trip = match
            }
        }
        try? context.save()
    }

    /// Erzeugt ein wasserfarbenes Platzhalter-Foto (Gradient + helle „Fisch"-Ellipse) —
    /// bewusst generisch, damit Screenshots ohne Kamera/Fotomediathek entstehen.
    private static func placeholderJPEG(hue: CGFloat) -> Data? {
        let size = CGSize(width: 800, height: 600)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let top = UIColor(hue: hue, saturation: 0.55, brightness: 0.75, alpha: 1)
            let bottom = UIColor(hue: hue, saturation: 0.70, brightness: 0.35, alpha: 1)
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: [top.cgColor, bottom.cgColor] as CFArray,
                                         locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: .zero,
                                      end: CGPoint(x: 0, y: size.height), options: [])
            } else {
                bottom.setFill()
                cg.fill(CGRect(origin: .zero, size: size))
            }
            // Helle Ellipse als stilisierte Fisch-Silhouette.
            UIColor(white: 1, alpha: 0.85).setFill()
            cg.fillEllipse(in: CGRect(x: 170, y: 240, width: 400, height: 130))
            UIColor(white: 1, alpha: 0.85).setFill()
            let tail = UIBezierPath()
            tail.move(to: CGPoint(x: 560, y: 305))
            tail.addLine(to: CGPoint(x: 650, y: 250))
            tail.addLine(to: CGPoint(x: 650, y: 360))
            tail.close()
            tail.fill()
        }
        return image.jpegData(compressionQuality: 0.7)
    }
}
