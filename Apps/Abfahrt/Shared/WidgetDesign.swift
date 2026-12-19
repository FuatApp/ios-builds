import Foundation
import CoreGraphics
import ImageIO
import SwiftUI
import UIKit

// Widget-Studio: was der Nutzer pro Widget gewählt hat. Mitglied von App UND Widget-Extension.
// Bewusst reine Werttypen: Persistenz, Pro-Grenze und Inhalte sind ohne Simulator testbar.

// MARK: - Zifferblätter

/// Eigene, im Code gezeichnete Zifferblätter (Vorbild: Instrumente im Auto, keine Bitmaps).
enum WidgetFace: String, Codable, CaseIterable {
    case gauge, mono, flip, nixie, lcd, splitFlap, photoOverlay

    /// Gratis gibt es genau diese zwei.
    var isFree: Bool { self == .gauge || self == .mono }
}

/// Akzentfarben. Alle erreichen auf allen Hintergrundtönen mindestens 4,5:1 (Unit-Test).
enum DashAccent: String, Codable, CaseIterable {
    case amber, ink, ice, signal, green, orange

    var isFree: Bool { self == .amber || self == .ink }

    var rgb: (r: Int, g: Int, b: Int) {
        switch self {
        case .amber: return (0xF2, 0xA3, 0x3A)
        case .ink: return (0xEC, 0xE8, 0xE1)
        case .ice: return (0x8F, 0xD3, 0xF0)
        case .signal: return (0xFF, 0x7A, 0x66)
        case .green: return (0x7F, 0xDB, 0x7A)
        case .orange: return (0xFF, 0x8F, 0x33)
        }
    }

    var color: Color { Color(red: Double(rgb.r) / 255, green: Double(rgb.g) / 255, blue: Double(rgb.b) / 255) }
}

/// Einfarbige Hintergründe (alle dunkel: das Auto bleibt blendfrei, heller Text bleibt lesbar).
enum BackgroundTone: String, Codable, CaseIterable {
    case anthracite, black, graphite, midnight, oxblood, forest

    var isFree: Bool { self == .anthracite || self == .black }

    var rgb: (r: Int, g: Int, b: Int) {
        switch self {
        case .anthracite: return (0x15, 0x17, 0x1B)
        case .black: return (0x00, 0x00, 0x00)
        case .graphite: return (0x23, 0x26, 0x2C)
        case .midnight: return (0x10, 0x1A, 0x2B)
        case .oxblood: return (0x2A, 0x12, 0x14)
        case .forest: return (0x12, 0x23, 0x1A)
        }
    }

    var color: Color { Color(red: Double(rgb.r) / 255, green: Double(rgb.g) / 255, blue: Double(rgb.b) / 255) }
}

// MARK: - Entwurf eines Widgets

struct WidgetDesign: Codable, Equatable {
    var face: WidgetFace = .mono
    var accent: DashAccent = .amber
    var tone: BackgroundTone = .anthracite
    /// Eigenes, bereits zugeschnittenes Hintergrundfoto im App-Group-Ordner (`bg-….jpg`).
    var photoFile: String?
    /// Abdunkelung über einem Foto (0…`maxDim`).
    var dim: Double = 0.35
    /// Nur Foto-Widget: Uhr im gewählten Zifferblatt über das Foto legen.
    var showsInfoOnPhoto: Bool = false

    static let maxDim = 0.8
    /// Ab diesem Wert bleibt Schrift über einem beliebigen Foto im Auto lesbar.
    static let minDimUnderText = 0.25

    init(face: WidgetFace = .mono, accent: DashAccent = .amber, tone: BackgroundTone = .anthracite,
         photoFile: String? = nil, dim: Double = 0.35, showsInfoOnPhoto: Bool = false) {
        self.face = face
        self.accent = accent
        self.tone = tone
        self.photoFile = photoFile
        self.dim = dim
        self.showsInfoOnPhoto = showsInfoOnPhoto
    }

    // Tolerant: ein unbekannter Wert (neuere Version, später ergänztes Feld) verwirft nicht alles.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = WidgetDesign()
        face = (try? c.decodeIfPresent(WidgetFace.self, forKey: .face)) ?? d.face
        accent = (try? c.decodeIfPresent(DashAccent.self, forKey: .accent)) ?? d.accent
        tone = (try? c.decodeIfPresent(BackgroundTone.self, forKey: .tone)) ?? d.tone
        photoFile = (try? c.decodeIfPresent(String.self, forKey: .photoFile)) ?? nil
        dim = (try? c.decodeIfPresent(Double.self, forKey: .dim)) ?? d.dim
        showsInfoOnPhoto = (try? c.decodeIfPresent(Bool.self, forKey: .showsInfoOnPhoto)) ?? d.showsInfoOnPhoto
    }

    /// Ausgangslage je Widget. Immer ein Gratis-Zifferblatt.
    static func initial(for kind: String) -> WidgetDesign {
        switch kind {
        case WidgetKind.clock, WidgetKind.trips, WidgetKind.weather:
            return WidgetDesign(face: .gauge)
        case WidgetKind.photo:
            return WidgetDesign(face: .mono, dim: 0)
        default:
            return WidgetDesign(face: .mono)
        }
    }

    /// Tatsächliche Abdunkelung: nie heller als lesbar, wenn Schrift über dem Foto liegt.
    func effectiveDim(hasTextOnPhoto: Bool) -> Double {
        let upper = min(Self.maxDim, max(0, dim))
        return hasTextOnPhoto ? max(Self.minDimUnderText, upper) : upper
    }
}

/// Alle Entwürfe + welche Widgets das Cockpit zeigt. Liegt als JSON in der App Group.
struct WidgetDesignBook: Codable, Equatable {
    var designs: [String: WidgetDesign] = [:]
    /// Reihenfolge im Cockpit. Unbekanntes und Doppeltes wird beim Lesen entfernt.
    var cockpit: [String] = WidgetKind.all

    init(designs: [String: WidgetDesign] = [:], cockpit: [String] = WidgetKind.all) {
        self.designs = designs
        self.cockpit = cockpit
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        designs = (try? c.decodeIfPresent([String: WidgetDesign].self, forKey: .designs)) ?? [:]
        cockpit = (try? c.decodeIfPresent([String].self, forKey: .cockpit)) ?? WidgetKind.all
    }

    func design(for kind: String) -> WidgetDesign { designs[kind] ?? .initial(for: kind) }

    var cockpitKinds: [String] {
        var seen = Set<String>()
        return cockpit.filter { WidgetKind.all.contains($0) && seen.insert($0).inserted }
    }

    /// Eigene Hintergrundfotos, die noch gebraucht werden (alles andere darf gelöscht werden).
    var referencedBackgrounds: Set<String> { Set(designs.values.compactMap { $0.photoFile }) }
}

// MARK: - Gratis / Pro

/// Die eine Stelle, die über die Pro-Grenze des Studios entscheidet.
enum DesignGate {
    /// Darf dieser Entwurf gespeichert werden? Sonst bleibt er Vorschau.
    static func isAllowed(_ design: WidgetDesign, kind: String, isPro: Bool) -> Bool {
        if isPro { return true }
        guard WidgetKind.free.contains(kind) else { return false }
        guard design.accent.isFree, design.tone.isFree, design.photoFile == nil else { return false }
        if kind == WidgetKind.photo { return !design.showsInfoOnPhoto }
        return design.face.isFree
    }

    /// Was das Widget wirklich zeichnet. Läuft Pro aus, fällt die Darstellung zurück, der gespeicherte
    /// Entwurf bleibt aber erhalten und ist nach einem erneuten Kauf wieder da.
    static func resolved(_ design: WidgetDesign, kind: String, isPro: Bool) -> WidgetDesign {
        if isPro { return design }
        var d = design
        if !d.face.isFree { d.face = WidgetDesign.initial(for: kind).face }
        if !d.accent.isFree { d.accent = .amber }
        if !d.tone.isFree { d.tone = .anthracite }
        d.photoFile = nil
        d.showsInfoOnPhoto = false
        return d
    }
}

extension WidgetKind {
    static func symbol(_ kind: String) -> String {
        switch kind {
        case clock: return "clock"
        case photo: return "photo"
        case parking: return "parkingsign"
        case trips: return "road.lanes"
        case weather: return "thermometer.medium"
        case countdown: return "calendar"
        default: return "square"
        }
    }
}

// MARK: - Zuschnitt des Hintergrundfotos (rein, testbar)

enum PhotoCrop {
    static let outputPixel: CGFloat = 640
    static let filePrefix = "bg-"

    /// Grundmaßstab: das Bild füllt das quadratische Sichtfeld gerade aus.
    static func baseScale(image: CGSize, viewport: CGFloat) -> CGFloat {
        let shortest = min(image.width, image.height)
        return shortest > 0 ? viewport / shortest : 1
    }

    /// Verschiebung so begrenzen, dass nie eine leere Fläche ins Sichtfeld rutscht.
    static func clampedOffset(_ offset: CGSize, image: CGSize, viewport: CGFloat, zoom: CGFloat) -> CGSize {
        let scale = baseScale(image: image, viewport: viewport) * max(1, zoom)
        let maxX = max(0, (image.width * scale - viewport) / 2)
        let maxY = max(0, (image.height * scale - viewport) / 2)
        return CGSize(width: min(maxX, max(-maxX, offset.width)),
                      height: min(maxY, max(-maxY, offset.height)))
    }

    /// Sichtbares Quadrat in Bild-Pixeln.
    static func pixelRect(image: CGSize, viewport: CGFloat, zoom: CGFloat, offset: CGSize) -> CGRect {
        let z = max(1, zoom)
        let scale = baseScale(image: image, viewport: viewport) * z
        let side = min(image.width, image.height) / z
        let clamped = clampedOffset(offset, image: image, viewport: viewport, zoom: z)
        let x = image.width / 2 - clamped.width / scale - side / 2
        let y = image.height / 2 - clamped.height / scale - side / 2
        return CGRect(x: min(image.width - side, max(0, x)),
                      y: min(image.height - side, max(0, y)),
                      width: side, height: side).integral
    }
}

// MARK: - Cockpit-Maße (rein, testbar)

/// Modell einer Auto-Anzeige in Punkten. Bewusst ein Modell: Das echte Layout legt iOS je Fahrzeug
/// fest, die Oberfläche sagt das auch. Alle Kacheln teilen sich dasselbe Verhältnis zur Anzeige.
enum CockpitGeometry {
    static let displayWidth: CGFloat = 460
    static let displayHeight: CGFloat = 212
    static let tile: CGFloat = 186
    static let gap: CGFloat = 12
    static let perPage = 2

    static func pages(of kinds: [String]) -> [[String]] {
        stride(from: 0, to: kinds.count, by: perPage).map { start in
            Array(kinds[start..<min(start + perPage, kinds.count)])
        }
    }
}

// MARK: - Inhalt eines Zifferblatts

struct ClockHands: Equatable {
    /// Grad im Uhrzeigersinn ab der positiven x-Achse (Bildschirmkoordinaten).
    var hourAngle: Double
    var minuteAngle: Double

    init(hour: Int, minute: Int) {
        hourAngle = -90 + Double(hour % 12) * 30 + Double(minute) * 0.5
        minuteAngle = -90 + Double(minute) * 6
    }
}

/// Was ein Zifferblatt anzeigt. Entsteht aus denselben Daten in App und Widget.
struct FaceContent: Equatable {
    var caption: String
    /// Kurzform für Fallblatt-Zeilen.
    var shortCaption: String?
    var symbol: String
    var value: String = ""
    var unit: String?
    var detail: String?
    var shortDetail: String?
    /// Zeigerstellung 0…1 (nil = kein Zeiger).
    var fraction: Double?
    var hands: ClockHands?
    /// Pflichtangabe unter dem Inhalt (Wetter: Marke).
    var footnote: String?
    var detailIsAlert = false
    var live = false
    /// Gesetzt = keine Daten; das Zifferblatt zeigt nur diesen Hinweis.
    var placeholder: String?

    var isPlaceholder: Bool { placeholder != nil }

    var spoken: String {
        if let placeholder { return "\(caption). \(placeholder)" }
        return [caption, value, unit, detail, footnote].compactMap { $0 }.joined(separator: " ")
    }

    /// Pflichtkennzeichnung für WeatherKit-Daten; bleibt in allen Sprachen die Marke.
    static let weatherMark = "\u{F8FF}\u{00A0}Weather"

    // MARK: Bausteine

    /// Dauer als (Wert, Einheit): „47 min", „2:05 h", „3 d". Reine Ziffern, damit auch Klapp-,
    /// Nixie- und Segmentanzeigen sie darstellen können.
    static func elapsed(_ seconds: TimeInterval) -> (value: String, unit: String) {
        let minutes = Int(max(0, seconds) / 60)
        if minutes < 60 { return (String(minutes), L("face.unit.min")) }
        if minutes < 48 * 60 {
            return (String(format: "%d:%02d", minutes / 60, minutes % 60), L("face.unit.h"))
        }
        return (String(minutes / 1_440), L("face.unit.d"))
    }

    static func temperature(_ celsius: Double) -> String {
        let f = MeasurementFormatter()
        f.locale = .current
        f.unitStyle = .short
        f.numberFormatter.maximumFractionDigits = 0
        let text = f.string(from: Measurement(value: celsius, unit: UnitTemperature.celsius))
        return text.filter { !$0.isWhitespace }
    }

    // MARK: Pro Widget

    static func clock(date: Date, style: ClockStyle, calendar: Calendar = .current) -> FaceContent {
        let parts = ClockParts(date: date, style: style)
        return FaceContent(
            caption: date.formatted(.dateTime.weekday(.wide)),
            shortCaption: date.formatted(.dateTime.weekday(.abbreviated)),
            symbol: "clock",
            value: parts.time,
            unit: parts.marker,
            detail: date.formatted(.dateTime.day().month(.wide)),
            shortDetail: date.formatted(.dateTime.day().month(.abbreviated)),
            fraction: nil,
            hands: ClockHands(hour: calendar.component(.hour, from: date),
                              minute: calendar.component(.minute, from: date)))
    }

    static func parking(spot: ParkSpot?, reminder: ParkingReminder? = nil, now: Date) -> FaceContent {
        let caption = L("face.parking.caption")
        if spot?.needsLocation == true {
            return FaceContent(caption: caption, symbol: "hand.tap", placeholder: L("face.parking.tap"))
        }
        // Laufende Parkzeit geht vor: Restzeit statt „seit". Angefangene Minuten zählen voll,
        // damit die Anzeige nie zu wenig Zeit verspricht, sondern erst am Ende auf 0 steht.
        if let reminder {
            let time = reminder.endsAt.formatted(date: .omitted, time: .shortened)
            let expired = reminder.isExpired(at: now)
            let left = elapsed(expired ? 0 : reminder.remaining(at: now) + 59)
            let total = reminder.endsAt.timeIntervalSince(spot?.parkedAt ?? now)
            return FaceContent(caption: caption, symbol: "parkingsign",
                               value: left.value, unit: left.unit,
                               detail: expired ? L("face.parking.expired") : LF("face.parking.until", time),
                               shortDetail: time,
                               fraction: total > 0 ? max(0, min(1, 1 - reminder.remaining(at: now) / total)) : 1,
                               detailIsAlert: expired)
        }
        guard let spot else {
            return FaceContent(caption: caption, symbol: "car", placeholder: L("face.parking.none"))
        }
        let span = now.timeIntervalSince(spot.parkedAt)
        let shown = elapsed(span)
        let since = LF("face.parking.since", spot.parkedAt.formatted(date: .omitted, time: .shortened))
        let name = spot.placeName.flatMap { $0.isEmpty ? nil : $0 }
        return FaceContent(caption: caption, symbol: "parkingsign",
                           value: shown.value, unit: shown.unit,
                           detail: name ?? since,
                           shortDetail: spot.parkedAt.formatted(date: .omitted, time: .shortened),
                           fraction: min(1, max(0, span / 86_400)))
    }

    static func trips(summary: TripLog.DaySummary, driving: Bool) -> FaceContent {
        let shown = elapsed(summary.duration)
        let count = summary.count == 1 ? L("face.trips.count.one") : LF("face.trips.count.other", summary.count)
        return FaceContent(caption: L("face.trips.caption"), symbol: "road.lanes",
                           value: shown.value, unit: shown.unit,
                           detail: count, shortDetail: "\(summary.count) ×",
                           fraction: min(1, summary.duration / 7_200),
                           live: driving)
    }

    static func weather(snapshot: WeatherSnapshot?, now: Date) -> FaceContent {
        let caption = L("face.weather.caption")
        guard let snapshot else {
            return FaceContent(caption: caption, symbol: "thermometer.medium", placeholder: L("face.weather.empty"))
        }
        let stale = snapshot.isStale(at: now)
        let asOf = LF("face.weather.asOf", snapshot.fetchedAt.formatted(date: .omitted, time: .shortened))
        return FaceContent(caption: caption, symbol: snapshot.symbolName,
                           value: temperature(snapshot.temperatureCelsius),
                           detail: stale ? asOf : snapshot.conditionText,
                           fraction: max(0, min(1, (snapshot.temperatureCelsius + 10) / 50)),
                           footnote: weatherMark,
                           detailIsAlert: stale)
    }

    static func countdown(_ countdown: Countdown?, now: Date) -> FaceContent {
        guard let countdown else {
            return FaceContent(caption: L("face.countdown.caption"), symbol: "calendar",
                               placeholder: L("face.countdown.empty"))
        }
        let days = countdown.daysLeft(from: now)
        let value: String
        let unit: String?
        switch days {
        case ..<0: value = L("face.countdown.passed"); unit = nil
        case 0: value = L("face.countdown.today"); unit = nil
        case 1: value = "1"; unit = L("face.countdown.day.one")
        default: value = String(days); unit = L("face.countdown.day.other")
        }
        return FaceContent(caption: countdown.title, symbol: "calendar",
                           value: value, unit: unit,
                           detail: countdown.date.formatted(.dateTime.day().month(.abbreviated).year()),
                           shortDetail: countdown.date.formatted(.dateTime.day().month(.abbreviated)),
                           fraction: days < 0 ? 0 : Double(21 - min(days, 20)) / 21)
    }

    static func photoHint(missing: Bool) -> FaceContent {
        FaceContent(caption: L("face.photo.caption"), symbol: "photo",
                    placeholder: L(missing ? "face.photo.missing" : "face.photo.empty"))
    }
}

/// Uhrzeit in Teilen, 12/24 h nach `ClockStyle`.
struct ClockParts {
    let time: String
    /// AM/PM-Kennung bei 12-h-Darstellung, sonst nil.
    let marker: String?

    init(date: Date, style: ClockStyle, locale: Locale = .current) {
        let uses12h: Bool
        switch style {
        case .h12: uses12h = true
        case .h24: uses12h = false
        case .system:
            let pattern = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? ""
            uses12h = pattern.contains("a")
        }
        let f = DateFormatter()
        f.locale = locale
        f.dateFormat = uses12h ? "h:mm" : "HH:mm"
        time = f.string(from: date)
        if uses12h {
            let m = DateFormatter()
            m.locale = locale
            m.dateFormat = "a"
            marker = m.string(from: date)
        } else {
            marker = nil
        }
    }
}

// MARK: - Fotos klein laden

enum PhotoLoader {
    /// Lädt ein Foto aus dem App-Group-Container verkleinert (ImageIO-Thumbnail, ohne das
    /// Original vollständig zu dekodieren) — Widget-Extensions haben ein knappes Speicherlimit.
    static func load(named name: String, maxPixel: CGFloat = 640) -> UIImage? {
        guard let url = PhotoFiles.url(for: name) else { return nil }
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}
