import WidgetKit
import SwiftUI
import UIKit

// Gemeinsame Bausteine aller Widgets: Deep-Links, Texte, Instrumententafel-Motive,
// Pro-Hinweis und Hintergrund. Gestaltung: tiefes Anthrazit, Bernstein als einziger Akzent,
// feine Skalenstriche, Ziffern mit monospacedDigit. Keine Verläufe, kein Glas, keine Emojis.

// MARK: - Deep-Links (die App wertet sie in `onOpenURL` aus)

enum DeepLink {
    static let pro = URL(string: "abfahrt://pro")!
    static let parking = URL(string: "abfahrt://parking")!
    static let parkingSave = URL(string: "abfahrt://parking/save")!
    static let trips = URL(string: "abfahrt://trips")!
    /// App zeigt dort Wetter samt vollständiger Apple-Weather-Attribution (Logo + Rechtslink).
    static let weather = URL(string: "abfahrt://weather")!
    static let countdown = URL(string: "abfahrt://countdown")!
    static let photo = URL(string: "abfahrt://photo")!
    static let clock = URL(string: "abfahrt://clock")!
}

// MARK: - Texte

/// Lokalisierter Text aus `Widget/Resources/*.lproj/Localizable.strings` (Bundle der Extension).
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

/// Lokalisierter Formattext, z. B. `LF("trips.count.other", 3)`.
func LF(_ key: String, _ args: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), locale: Locale.current, arguments: args)
}

/// Pflicht-Kennzeichnung für WeatherKit-Daten: Apple-Weather-Marke („ Weather").
/// Bleibt in allen Sprachen unübersetzt, weil es die Marke ist. Die vollständige
/// Attribution (Logo + Link zu den Datenquellen) zeigt die App unter `abfahrt://weather`.
let appleWeatherMark = FaceContent.weatherMark

enum Fmt {
    /// Temperatur in der Einheit der Region (°C/°F), ganzzahlig.
    static func temperature(_ celsius: Double) -> String {
        let f = MeasurementFormatter()
        f.locale = .current
        f.unitStyle = .short
        f.numberFormatter.maximumFractionDigits = 0
        return f.string(from: Measurement(value: celsius, unit: UnitTemperature.celsius))
    }

    /// Dauer kurz, z. B. „1 h 12 min" / „1 Std. 12 Min.".
    static func duration(_ seconds: TimeInterval) -> String {
        DurationText.short(seconds)
    }

    static func shortTime(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }
}

// MARK: - Motiv: feine Skalenstriche

/// Reihe feiner Skalenstriche wie auf einem Instrument. `lit` Striche von links leuchten
/// bernsteinfarben, der Rest bleibt grau. Jeder fünfte Strich ist länger.
struct ScaleTicks: View {
    var count: Int = 21
    var lit: Int = 0
    var height: CGFloat = 7

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                Rectangle()
                    .fill(i < lit ? Palette.amber : Palette.scaleOff)
                    .frame(width: 1, height: i % 5 == 0 ? height : height * 0.55)
                if i < count - 1 { Spacer(minLength: 0) }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Kleine Kopfzeile: Beschriftung in Versalien + Symbol, wie die Gravur über einer Anzeige.
struct GaugeLabel: View {
    let text: String
    let symbol: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.amber)
                .widgetAccentable()
            Text(text.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Palette.inkDim)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Pro-Hinweis

/// Ruhiger, ehrlicher Hinweis statt Inhalt, wenn ein Pro-Widget ohne Pro platziert ist.
struct ProLockedView: View {
    let title: String
    let symbol: String
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "lock")
                    .font(.system(size: 18, weight: .semibold))
            }
            .widgetURL(DeepLink.pro)
        case .accessoryInline:
            Text(LF("pro.inline", title))
                .widgetURL(DeepLink.pro)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).widgetAccentable()
                Text(L("pro.locked.short")).font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(DeepLink.pro)
        default:
            VStack(alignment: .leading, spacing: 6) {
                GaugeLabel(text: title, symbol: symbol)
                ScaleTicks(lit: 0)
                Spacer(minLength: 0)
                Image(systemName: "lock")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Palette.amber)
                    .widgetAccentable()
                Text(L("pro.locked.title"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(L("pro.locked.body"))
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.inkDim)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .widgetURL(DeepLink.pro)
        }
    }
}

// MARK: - Hintergrund

extension View {
    /// Anthrazit-Fläche für Home-Bildschirm/CarPlay, transparent auf dem Sperrbildschirm.
    /// In CarPlay entfernt das System den Hintergrund selbst (containerBackgroundRemovable).
    func dashBackground(_ family: WidgetFamily) -> some View {
        containerBackground(for: .widget) {
            switch family {
            case .accessoryCircular, .accessoryRectangular, .accessoryInline:
                Color.clear
            default:
                Palette.panel
            }
        }
    }
}

extension View {
    /// Hintergrund nach dem Entwurf des Nutzers (Ton, optional Foto + Abdunkelung).
    func designBackground(_ family: WidgetFamily, design: WidgetDesign, photo: UIImage?) -> some View {
        containerBackground(for: .widget) {
            switch family {
            case .accessoryCircular, .accessoryRectangular, .accessoryInline:
                Color.clear
            default:
                FaceBackdrop(design: design, photo: photo)
            }
        }
    }
}

/// Eigenes Hintergrundfoto eines Entwurfs. Klein, damit das Speicherlimit der Extension hält.
func designPhoto(_ design: WidgetDesign) -> UIImage? {
    design.photoFile.flatMap { PhotoLoader.load(named: $0, maxPixel: 480) }
}

/// Zentrale Liste der Familien, damit alle Widgets gleich deklariert sind.
/// `systemSmall` ist die einzige Familie, die CarPlay (iOS 26) zeigt — ohne Opt-in.
enum Families {
    static let carOnly: [WidgetFamily] = [.systemSmall]
    static let carAndLock: [WidgetFamily] = [.systemSmall, .accessoryRectangular, .accessoryCircular]
    static let carAndLockInline: [WidgetFamily] = [.systemSmall, .accessoryRectangular, .accessoryCircular, .accessoryInline]
}
