import WidgetKit
import SwiftUI

/// Liest die Zusammenfassung aus dem geteilten App-Group-Store (von der App geschrieben).
struct ShelfEntry: TimelineEntry {
    let date: Date
    let data: WidgetData
}

struct ShelfProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShelfEntry {
        ShelfEntry(date: .now, data: WidgetData(streak: 7, booksThisYear: 12, pagesThisYear: 3480,
                                                currentBookTitle: "The Midnight Library", currentBookProgress: 0.6))
    }

    func getSnapshot(in context: Context, completion: @escaping (ShelfEntry) -> Void) {
        completion(ShelfEntry(date: .now, data: SharedStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShelfEntry>) -> Void) {
        let entry = ShelfEntry(date: .now, data: SharedStore.load())
        // Mitternacht: Streak/Datum kann sich ändern → dann neu laden.
        let nextMidnight = Calendar.current.nextDate(after: .now, matching: DateComponents(hour: 0, minute: 1),
                                                     matchingPolicy: .nextTime) ?? .now.addingTimeInterval(3600)
        completion(Timeline(entries: [entry], policy: .after(nextMidnight)))
    }
}

struct ShelfWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShelfEntry

    var body: some View {
        switch family {
        case .systemSmall: small
        default: medium
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "flame.fill").foregroundStyle(.orange)
                Text("\(entry.data.streak)").font(.system(.title, design: .rounded, weight: .bold))
            }
            Text("widget.streak").font(.caption2).foregroundStyle(.secondary)
            Spacer()
            Text("widget.booksThisYear \(entry.data.booksThisYear)")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding()
    }

    private var medium: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill").foregroundStyle(.orange)
                    Text("\(entry.data.streak)").font(.system(.title, design: .rounded, weight: .bold))
                }
                Text("widget.streak").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text("widget.booksThisYear \(entry.data.booksThisYear)").font(.caption2)
                Text("widget.pagesThisYear \(entry.data.pagesThisYear)").font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            if let title = entry.data.currentBookTitle {
                VStack(alignment: .trailing, spacing: 6) {
                    Text("widget.reading").font(.caption2).foregroundStyle(.secondary)
                    Text(title).font(.footnote.weight(.semibold)).lineLimit(2).multilineTextAlignment(.trailing)
                    ProgressView(value: entry.data.currentBookProgress).frame(width: 90)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

struct ShelfWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SharedStore.widgetKind, provider: ShelfProvider()) { entry in
            ShelfWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Shelf")
        .description("widget.description")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
