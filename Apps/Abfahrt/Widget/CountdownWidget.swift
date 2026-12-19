import WidgetKit
import SwiftUI
import UIKit

/// Countdown (Pro): ganze Tage bis zu einem Datum (Urlaub, HU/TÜV …).
struct CountdownEntry: TimelineEntry {
    let date: Date
    let locked: Bool
    let countdown: Countdown?
    var design: WidgetDesign = .initial(for: WidgetKind.countdown)
    var photo: UIImage?
}

struct CountdownProvider: TimelineProvider {
    func placeholder(in context: Context) -> CountdownEntry {
        CountdownEntry(date: .now, locked: false, countdown: Self.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (CountdownEntry) -> Void) {
        let store = SharedStore.shared
        if context.isPreview {
            completion(CountdownEntry(date: .now, locked: false, countdown: store.countdown ?? Self.sample))
        } else {
            let design = store.resolvedDesign(kind: WidgetKind.countdown)
            completion(CountdownEntry(date: .now, locked: !store.isPro, countdown: store.countdown,
                                      design: design, photo: designPhoto(design)))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CountdownEntry>) -> Void) {
        let store = SharedStore.shared
        store.markWidgetSeen(kind: WidgetKind.countdown)
        let now = Date()
        let locked = !store.isPro
        let countdown = store.countdown
        let calendar = Calendar.current
        let design = store.resolvedDesign(kind: WidgetKind.countdown)
        let photo = designPhoto(design)
        var entries = [CountdownEntry(date: now, locked: locked, countdown: countdown, design: design, photo: photo)]
        // Die Zahl ändert sich nur um Mitternacht: drei Tage vorausplanen.
        var day = calendar.startOfDay(for: now)
        for _ in 0..<3 {
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            entries.append(CountdownEntry(date: next, locked: locked, countdown: countdown, design: design, photo: photo))
            day = next
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    static let sample = Countdown(title: L("countdown.sample.title"),
                                  date: Calendar.current.date(byAdding: .day, value: 23, to: Date()) ?? Date())
}

struct CountdownWidgetView: View {
    let entry: CountdownEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if entry.locked {
                ProLockedView(title: L("countdown.label"), symbol: "calendar")
            } else {
                content.widgetURL(DeepLink.countdown)
            }
        }
        .designBackground(family, design: entry.design, photo: entry.photo)
    }

    /// Großer Wert + Einheit, z. B. („23", „Tage") / („Heute", nil).
    private func value(_ c: Countdown) -> (number: String, unit: String?) {
        let days = c.daysLeft(from: entry.date)
        switch days {
        case ..<0: return (L("countdown.passed"), nil)
        case 0: return (L("countdown.today"), nil)
        case 1: return ("1", L("countdown.day.one"))
        default: return (String(days), L("countdown.day.other"))
        }
    }

    @ViewBuilder private var content: some View {
        if let c = entry.countdown {
            let v = value(c)
            switch family {
            case .accessoryInline:
                Text(verbatim: "\(c.title): \(v.number)\(v.unit.map { " " + $0 } ?? "")")
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Text(verbatim: v.number)
                            .font(.system(size: v.unit == nil ? 12 : 20, weight: .semibold))
                            .monospacedDigit()
                            .minimumScaleFactor(0.5)
                            .widgetAccentable()
                        if let unit = v.unit {
                            Text(verbatim: unit).font(.system(size: 9)).lineLimit(1).minimumScaleFactor(0.6)
                        }
                    }
                    .padding(4)
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text(c.title).font(.caption.weight(.semibold)).lineLimit(1).widgetAccentable()
                    Text(verbatim: v.unit.map { "\(v.number) \($0)" } ?? v.number)
                        .font(.headline).monospacedDigit()
                    Text(c.date.formatted(date: .abbreviated, time: .omitted)).font(.caption)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default:
                FaceView(face: entry.design.face, accent: entry.design.accent.color,
                         content: .countdown(c, now: entry.date))
            }
        } else {
            switch family {
            case .accessoryInline:
                Text(L("countdown.empty.short"))
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "calendar.badge.plus").font(.system(size: 16))
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("countdown.label")).font(.headline).widgetAccentable()
                    Text(L("countdown.empty.short")).font(.caption).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default:
                FaceView(face: entry.design.face, accent: entry.design.accent.color,
                         content: .countdown(nil, now: entry.date))
            }
        }
    }
}

struct CountdownWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.countdown, provider: CountdownProvider()) { entry in
            CountdownWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("widget.countdown.name"))
        .description(Text("widget.countdown.description"))
        .supportedFamilies(Families.carAndLockInline)
        .contentMarginsDisabled()
        .containerBackgroundRemovable(false)
    }
}
