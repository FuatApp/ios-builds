import Foundation
import UIKit

/// Demo-Bestand NUR für `-uitest` / `-uiScreenshots` (LaunchFlags). Wird nirgends sonst gesät.
/// Feste Uhr der Store-Screenshots: passt zur Statusleiste 9:41 (`simctl status_bar`, codemagic.yaml).
enum DemoClock {
    static func date(calendar: Calendar = DemoClock.gregorian) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 6, day: 9, hour: 9, minute: 41)) ?? Date()
    }

    static var gregorian: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }
}

/// „Jetzt" der Oberfläche: in Screenshots fest, sonst die echte Uhr.
enum AppClock {
    static var now: Date { LaunchFlags.screenshots ? DemoClock.date() : Date() }
}

enum DemoData {
    static let parkingCoordinate = Coordinate(latitude: 48.13743, longitude: 11.57549)

    /// `-uiScreenshots -uiScreenshotsFree`: reiche Demo, aber NICHT Pro (Paywall mit Preisen).
    static var freeScreenshots: Bool { ProcessInfo.processInfo.arguments.contains("-uiScreenshotsFree") }
    static var demoIsPro: Bool { LaunchFlags.screenshots && !freeScreenshots }

    /// Optional: echte Beispielfotos unter Resources/Demo/demo_photo_1.jpg … _3.jpg.
    /// Fehlen sie, zeichnet `DemoPhoto` einen eigenen Platzhalter.
    static let photoCount = 3

    static func seed(into store: SharedStore, pro: Bool, now: Date = AppClock.now, calendar: Calendar = .current) {
        guard LaunchFlags.isAutomation else { return }

        let today = todayTrips(now: now, calendar: calendar)
        let parkedAt = today.last?.end ?? now.addingTimeInterval(-47 * 60)
        store.parkSpot = ParkSpot(parkedAt: parkedAt,
                                  coordinate: parkingCoordinate,
                                  placeName: nil,
                                  accuracyMeters: 12)
        store.parkingReminder = ParkingReminder(
            kind: .disc,
            endsAt: ParkingDisc.endTime(arrival: parkedAt, allowedMinutes: 120, calendar: calendar),
            discTime: ParkingDisc.discTime(arrival: parkedAt, calendar: calendar))

        var trips = today
        // Die sechs Tage davor (feste Muster, deterministisch).
        let startOfDay = calendar.startOfDay(for: now)
        let pattern: [[(hour: Int, minute: Int, length: Double)]] = [
            [(7, 40, 26), (17, 5, 33)],
            [(8, 10, 22)],
            [(7, 35, 28), (12, 20, 14), (18, 0, 41)],
            [],
            [(9, 15, 55), (16, 45, 52)],
            [(7, 50, 24), (17, 30, 29)],
        ]
        for (offset, day) in pattern.enumerated() {
            guard let date = calendar.date(byAdding: .day, value: -(offset + 1), to: startOfDay) else { continue }
            for slot in day {
                guard let start = calendar.date(bySettingHour: slot.hour, minute: slot.minute, second: 0, of: date) else { continue }
                trips.append(Trip(id: UUID(), start: start, end: start.addingTimeInterval(slot.length * 60), source: .motion))
            }
        }
        store.tripLog = TripLog(trips: trips.sorted { $0.start < $1.start })

        store.weather = WeatherSnapshot(temperatureCelsius: 14,
                                        symbolName: "cloud.sun.fill",
                                        conditionText: L("demo.weather.condition"),
                                        fetchedAt: now.addingTimeInterval(-10 * 60),
                                        coordinate: parkingCoordinate.rounded)
        store.lastLocation = parkingCoordinate
        store.countdown = Countdown(title: L("demo.countdown.title"),
                                    date: calendar.date(byAdding: .day, value: 12, to: now) ?? now)
        var settings = Settings()
        settings.greetingSoundOn = true
        settings.arrivalSoundOn = true
        store.settings = settings
        store.isPro = pro
        store.photoFiles = seedPhotos(count: pro ? photoCount : PhotoFiles.freeLimit)
        for kind in WidgetKind.all { store.markWidgetSeen(kind: kind, at: now.addingTimeInterval(-3_600)) }
        UserDefaults.standard.set(today.last?.start ?? now.addingTimeInterval(-3_600), forKey: "ledger.start")
        UserDefaults.standard.set(parkedAt, forKey: "ledger.end")
    }

    /// Drei Fahrten am Tag von `now`, alle vor `now` und bei Tageslicht. Ist es dafür noch zu früh
    /// (CI-Läufe mit echter Uhr nachts), werden sie gleichmäßig in den bisherigen Tag gelegt.
    static func todayTrips(now: Date, calendar: Calendar = .current) -> [Trip] {
        let startOfDay = calendar.startOfDay(for: now)
        let slots: [(hour: Int, minute: Int, length: Double)] = [(6, 48, 24), (7, 30, 17), (8, 23, 31)]
        let fixed: [Trip] = slots.compactMap { slot in
            guard let start = calendar.date(bySettingHour: slot.hour, minute: slot.minute, second: 0, of: now) else { return nil }
            return Trip(id: UUID(), start: start, end: start.addingTimeInterval(slot.length * 60), source: .shortcut)
        }
        if fixed.count == slots.count, fixed.allSatisfy({ ($0.end ?? now) <= now }) { return fixed }

        let span = now.timeIntervalSince(startOfDay)
        let fractions: [(Double, Double)] = [(0.25, 24), (0.55, 17), (0.8, 31)]
        return fractions.map { entry in
            let start = startOfDay.addingTimeInterval(span * entry.0)
            return Trip(id: UUID(), start: start, end: start.addingTimeInterval(min(entry.1 * 60, span * 0.12)), source: .shortcut)
        }
    }

    private static func seedPhotos(count: Int) -> [String] {
        guard let dir = PhotoFiles.directory else { return [] }
        return (1...max(1, count)).compactMap { index in
            let name = "demo_\(index).jpg"
            guard let jpeg = DemoPhoto.jpeg(index: index) else { return nil }
            do {
                try jpeg.write(to: dir.appendingPathComponent(name), options: .atomic)
                return name
            } catch {
                return nil
            }
        }
    }

    /// Beispielwerte für die Paywall-Vorschau, falls (noch) keine echten Daten existieren.
    /// Werden dort ausdrücklich als „Beispiel" beschriftet.
    static func sampleWeather(now: Date) -> WeatherSnapshot {
        WeatherSnapshot(temperatureCelsius: 14, symbolName: "cloud.sun.fill",
                        conditionText: L("demo.weather.condition"), fetchedAt: now,
                        coordinate: parkingCoordinate.rounded)
    }

    static func sampleCountdown(now: Date) -> Countdown {
        Countdown(title: L("demo.countdown.title"),
                  date: Calendar.current.date(byAdding: .day, value: 12, to: now) ?? now)
    }
}

/// Demo-Foto für Screenshots: Resources/Demo/demo_photo_<n>.jpg, sonst selbst gezeichnet.
enum DemoPhoto {
    static func jpeg(index: Int) -> Data? {
        let name = "demo_photo_\(index)"
        if let url = Bundle.main.url(forResource: name, withExtension: "jpg")
            ?? Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "Demo"),
           let data = try? Data(contentsOf: url),
           let image = UIImage(data: data) {
            return PhotoLibrary.downscale(image, maxPixel: PhotoFiles.maxPixel).jpegData(compressionQuality: 0.82)
        }
        return placeholder(index: index).jpegData(compressionQuality: 0.85)
    }

    /// Eigene Grafik: Passstraße in der Dämmerung, Lichtpunkte entlang der Fahrbahn.
    static func placeholder(index: Int) -> UIImage {
        let size = CGSize(width: 900, height: 900)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let skies: [(UIColor, UIColor)] = [
            (UIColor(red: 0.10, green: 0.13, blue: 0.22, alpha: 1), UIColor(red: 0.93, green: 0.55, blue: 0.27, alpha: 1)),
            (UIColor(red: 0.08, green: 0.19, blue: 0.27, alpha: 1), UIColor(red: 0.62, green: 0.76, blue: 0.78, alpha: 1)),
            (UIColor(red: 0.16, green: 0.11, blue: 0.20, alpha: 1), UIColor(red: 0.85, green: 0.42, blue: 0.40, alpha: 1)),
        ]
        let sky = skies[abs(index - 1) % skies.count]
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            let colors = [sky.0.cgColor, sky.1.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 560), options: [.drawsAfterEndLocation])
            }
            // Berge
            let ridge = UIBezierPath()
            ridge.move(to: CGPoint(x: 0, y: 560))
            let peaks: [CGFloat] = [470, 520, 400, 500, 430, 540, 460]
            for (i, y) in peaks.enumerated() {
                let shift = CGFloat((index * 12) % 40)
                ridge.addLine(to: CGPoint(x: CGFloat(i + 1) * 900 / CGFloat(peaks.count), y: y + shift))
            }
            ridge.addLine(to: CGPoint(x: 900, y: 900))
            ridge.addLine(to: CGPoint(x: 0, y: 900))
            ridge.close()
            UIColor(red: 0.07, green: 0.08, blue: 0.10, alpha: 1).setFill()
            ridge.fill()
            // Straße
            let road = UIBezierPath()
            road.move(to: CGPoint(x: 150, y: 900))
            road.addCurve(to: CGPoint(x: 470, y: 590), controlPoint1: CGPoint(x: 330, y: 760), controlPoint2: CGPoint(x: 560, y: 680))
            road.addLine(to: CGPoint(x: 490, y: 590))
            road.addCurve(to: CGPoint(x: 780, y: 900), controlPoint1: CGPoint(x: 620, y: 690), controlPoint2: CGPoint(x: 560, y: 780))
            road.close()
            UIColor(red: 0.16, green: 0.17, blue: 0.19, alpha: 1).setFill()
            road.fill()
            // Lichtpunkte
            UIColor(red: 1.0, green: 0.72, blue: 0.30, alpha: 1).setFill()
            for i in 0..<7 {
                let t = CGFloat(i) / 7
                let d = 18 * (1 - t) + 4
                let x = 470 - 10 * t + 40 * sin(t * 6)
                let y = 860 - 260 * t
                cg.fillEllipse(in: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d))
            }
        }
    }
}
