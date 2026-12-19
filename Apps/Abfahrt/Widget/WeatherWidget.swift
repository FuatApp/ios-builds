import WidgetKit
import SwiftUI
import WeatherKit
import CoreLocation
import UIKit

/// Wetter jetzt (Pro). Zeigt den Snapshot aus der App Group; ist er älter als 30 Minuten und
/// ein (gerundeter) letzter Standort bekannt, lädt der Provider selbst per WeatherKit nach und
/// schreibt das Ergebnis zurück. Älter als 3 h → als veraltet gekennzeichnet („Stand 08:12").
/// Attribution: Apple-Weather-Marke im Widget; Logo + Rechtslink in der App (`abfahrt://weather`).
struct WeatherEntry: TimelineEntry {
    let date: Date
    let locked: Bool
    let snapshot: WeatherSnapshot?
    var design: WidgetDesign = .initial(for: WidgetKind.weather)
    var photo: UIImage?
}

struct WeatherProvider: TimelineProvider {
    /// Ab diesem Alter versucht das Widget einen Neuabruf.
    static let refreshAfter: TimeInterval = 30 * 60

    func placeholder(in context: Context) -> WeatherEntry {
        WeatherEntry(date: .now, locked: false, snapshot: Self.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (WeatherEntry) -> Void) {
        let store = SharedStore.shared
        if context.isPreview {
            completion(WeatherEntry(date: .now, locked: false, snapshot: store.weather ?? Self.sample))
        } else {
            let design = store.resolvedDesign(kind: WidgetKind.weather)
            completion(WeatherEntry(date: .now, locked: !store.isPro, snapshot: store.weather,
                                    design: design, photo: designPhoto(design)))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeatherEntry>) -> Void) {
        let store = SharedStore.shared
        store.markWidgetSeen(kind: WidgetKind.weather)
        let now = Date()
        let locked = !store.isPro
        let current = store.weather
        let design = store.resolvedDesign(kind: WidgetKind.weather)
        let photo = designPhoto(design)
        let needsFetch = current.map { now.timeIntervalSince($0.fetchedAt) > Self.refreshAfter } ?? true

        guard !locked, needsFetch, let location = store.lastLocation else {
            completion(Self.timeline(now: now, locked: locked, snapshot: current, design: design, photo: photo))
            return
        }

        Task {
            var snapshot = current
            if let fresh = await Self.fetch(at: location) {
                SharedStore.shared.weather = fresh
                snapshot = fresh
            }
            completion(Self.timeline(now: now, locked: locked, snapshot: snapshot, design: design, photo: photo))
        }
    }

    private static func timeline(now: Date, locked: Bool, snapshot: WeatherSnapshot?,
                                 design: WidgetDesign, photo: UIImage?) -> Timeline<WeatherEntry> {
        var entries = [WeatherEntry(date: now, locked: locked, snapshot: snapshot, design: design, photo: photo)]
        // Eigener Eintrag genau dann, wenn der Wert die 3-h-Grenze überschreitet → „veraltet".
        if let snapshot, !locked {
            let staleAt = snapshot.fetchedAt.addingTimeInterval(3 * 3_600 + 1)
            if staleAt > now && staleAt < now.addingTimeInterval(refreshAfter) {
                entries.append(WeatherEntry(date: staleAt, locked: locked, snapshot: snapshot, design: design, photo: photo))
            }
        }
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(refreshAfter)))
    }

    /// Ein Abruf der aktuellen Bedingungen. Fehler (kein Netz, Kontingent) → nil, alter Wert bleibt.
    static func fetch(at coordinate: Coordinate) async -> WeatherSnapshot? {
        let rounded = coordinate.rounded
        let location = CLLocation(latitude: rounded.latitude, longitude: rounded.longitude)
        do {
            let current = try await WeatherService.shared.weather(for: location, including: .current)
            return WeatherSnapshot(
                temperatureCelsius: current.temperature.converted(to: .celsius).value,
                symbolName: current.symbolName,
                conditionText: current.condition.description,
                fetchedAt: Date(),
                coordinate: rounded)
        } catch {
            return nil
        }
    }

    static let sample = WeatherSnapshot(temperatureCelsius: 14, symbolName: "cloud.sun",
                                        conditionText: L("weather.sample.condition"),
                                        fetchedAt: Date(),
                                        coordinate: Coordinate(latitude: 52.52, longitude: 13.40))
}

struct WeatherWidgetView: View {
    let entry: WeatherEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if entry.locked {
                ProLockedView(title: L("weather.label"), symbol: "thermometer.medium")
            } else {
                content.widgetURL(DeepLink.weather)
            }
        }
        .designBackground(family, design: entry.design, photo: entry.photo)
    }

    private var stale: Bool { entry.snapshot?.isStale(at: entry.date) ?? false }

    @ViewBuilder private var content: some View {
        if let snap = entry.snapshot {
            switch family {
            case .accessoryInline:
                Text(verbatim: "\(Fmt.temperature(snap.temperatureCelsius)) \(snap.conditionText) · \(appleWeatherMark)")
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: snap.symbolName).font(.system(size: 14)).widgetAccentable()
                        Text(Fmt.temperature(snap.temperatureCelsius))
                            .font(.system(size: 15, weight: .semibold))
                            .monospacedDigit()
                            .minimumScaleFactor(0.6)
                        Text(verbatim: "\u{F8FF}").font(.system(size: 8))
                            .accessibilityLabel(Text(verbatim: appleWeatherMark))
                    }
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Image(systemName: snap.symbolName).widgetAccentable()
                        Text(Fmt.temperature(snap.temperatureCelsius)).font(.headline).monospacedDigit()
                    }
                    Text(stale ? LF("weather.asOf", Fmt.shortTime(snap.fetchedAt)) : snap.conditionText)
                        .font(.caption).lineLimit(1)
                    Text(verbatim: appleWeatherMark).font(.caption2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default:
                FaceView(face: entry.design.face, accent: entry.design.accent.color,
                         content: .weather(snapshot: snap, now: entry.date))
            }
        } else {
            empty
        }
    }

    @ViewBuilder private var empty: some View {
        switch family {
        case .accessoryInline:
            Text(L("weather.empty.short"))
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "location.slash").font(.system(size: 16))
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text(L("weather.label")).font(.headline).widgetAccentable()
                Text(L("weather.empty.short")).font(.caption).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            FaceView(face: entry.design.face, accent: entry.design.accent.color,
                     content: .weather(snapshot: nil, now: entry.date))
        }
    }

    /// Skala von -10 °C (0 Striche) bis +40 °C (21 Striche).
    static func tickLevel(_ celsius: Double) -> Int {
        let fraction = (celsius + 10) / 50
        return max(0, min(21, Int((fraction * 21).rounded())))
    }
}

struct WeatherWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.weather, provider: WeatherProvider()) { entry in
            WeatherWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("widget.weather.name"))
        .description(Text("widget.weather.description"))
        .supportedFamilies(Families.carAndLockInline)
        .contentMarginsDisabled()
        .containerBackgroundRemovable(false)
    }
}
