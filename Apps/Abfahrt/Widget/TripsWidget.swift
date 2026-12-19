import WidgetKit
import SwiftUI
import UIKit

/// Fahrten heute (Pro): Fahrzeit gesamt + Anzahl, aus `TripLog.summary`.
struct TripsEntry: TimelineEntry {
    let date: Date
    let locked: Bool
    let summary: TripLog.DaySummary
    let driving: Bool
    var design: WidgetDesign = .initial(for: WidgetKind.trips)
    var photo: UIImage?
}

struct TripsProvider: TimelineProvider {
    func placeholder(in context: Context) -> TripsEntry {
        TripsEntry(date: .now, locked: false, summary: .init(count: 3, duration: 52 * 60), driving: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (TripsEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
        } else {
            let store = SharedStore.shared
            let design = store.resolvedDesign(kind: WidgetKind.trips)
            completion(Self.entry(at: Date(), store: store, design: design, photo: designPhoto(design)))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TripsEntry>) -> Void) {
        let store = SharedStore.shared
        store.markWidgetSeen(kind: WidgetKind.trips)
        let now = Date()
        let design = store.resolvedDesign(kind: WidgetKind.trips)
        let photo = designPhoto(design)
        let first = Self.entry(at: now, store: store, design: design, photo: photo)
        var entries = [first]
        let calendar = Calendar.current
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
            ?? now.addingTimeInterval(3_600)

        if !first.locked && first.driving {
            // Laufende Fahrt: Fahrzeit alle 5 Minuten weiterzählen (eine Stunde voraus).
            for step in 1...12 {
                let d = now.addingTimeInterval(Double(step) * 300)
                if d >= midnight { break }
                entries.append(Self.entry(at: d, store: store, design: design, photo: photo))
            }
            completion(Timeline(entries: entries, policy: .atEnd))
        } else {
            // Ruhe: um Mitternacht auf „heute 0" springen. Neue Fahrten lädt die App gezielt nach.
            entries.append(Self.entry(at: midnight, store: store, design: design, photo: photo))
            completion(Timeline(entries: entries, policy: .atEnd))
        }
    }

    static func entry(at date: Date, store: SharedStore, design: WidgetDesign, photo: UIImage?) -> TripsEntry {
        let log = store.tripLog
        return TripsEntry(date: date,
                          locked: !store.isPro,
                          summary: log.summary(for: date, now: date),
                          driving: log.openTrip != nil,
                          design: design,
                          photo: photo)
    }
}

struct TripsWidgetView: View {
    let entry: TripsEntry
    @Environment(\.widgetFamily) private var family

    private var countText: String {
        entry.summary.count == 1 ? L("trips.count.one") : LF("trips.count.other", entry.summary.count)
    }

    var body: some View {
        Group {
            if entry.locked {
                ProLockedView(title: L("trips.label"), symbol: "road.lanes")
            } else {
                content.widgetURL(DeepLink.trips)
            }
        }
        .designBackground(family, design: entry.design, photo: entry.photo)
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Text(verbatim: String(entry.summary.count))
                        .font(.system(size: 20, weight: .semibold))
                        .monospacedDigit()
                        .widgetAccentable()
                    Image(systemName: "road.lanes").font(.system(size: 11))
                }
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label(L("trips.label"), systemImage: "road.lanes")
                    .font(.caption.weight(.semibold))
                    .widgetAccentable()
                Text(Fmt.duration(entry.summary.duration)).font(.headline).monospacedDigit()
                Text(countText).font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            FaceView(face: entry.design.face, accent: entry.design.accent.color,
                     content: .trips(summary: entry.summary, driving: entry.driving))
        }
    }
}

struct TripsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.trips, provider: TripsProvider()) { entry in
            TripsWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("widget.trips.name"))
        .description(Text("widget.trips.description"))
        .supportedFamilies(Families.carAndLock)
        .contentMarginsDisabled()
        .containerBackgroundRemovable(false)
    }
}
