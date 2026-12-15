import WidgetKit
import SwiftUI

/// Widget „Nächster Ablauf" (nur systemSmall, free). Liest die Zusammenfassung aus dem
/// geteilten App-Group-Store (von der App geschrieben) — kein SwiftData im Widget.
struct BelegtresorEntry: TimelineEntry {
    let date: Date
    let data: WidgetData
}

struct BelegtresorProvider: TimelineProvider {
    func placeholder(in context: Context) -> BelegtresorEntry {
        BelegtresorEntry(
            date: .now,
            data: WidgetData(
                nextExpiryName: "Espressomaschine",
                nextExpiryDate: Calendar.current.date(byAdding: .day, value: 12, to: .now),
                activeCount: 8
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (BelegtresorEntry) -> Void) {
        completion(BelegtresorEntry(date: .now, data: SharedStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BelegtresorEntry>) -> Void) {
        // Ein Entry pro Tag (Mitternacht) für die nächsten 7 Tage, Policy .atEnd —
        // „in X Tagen" bleibt korrekt, ohne dass die App laufen muss.
        let data = SharedStore.load()
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: .now)

        var entries = [BelegtresorEntry(date: .now, data: data)]
        for offset in 1...7 {
            if let entryDate = calendar.date(byAdding: .day, value: offset, to: startOfToday) {
                entries.append(BelegtresorEntry(date: entryDate, data: data))
            }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct BelegtresorWidgetView: View {
    let entry: BelegtresorEntry

    var body: some View {
        if let name = entry.data.nextExpiryName, let end = entry.data.nextExpiryDate {
            content(name: name, end: end)
        } else {
            empty
        }
    }

    private func content(name: String, end: Date) -> some View {
        let days = daysRemaining(until: end, now: entry.date, calendar: Calendar.current)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "shield.checkered")
                    .font(.caption)
                    .foregroundStyle(Color(red: 0.15, green: 0.38, blue: 0.72))
                Text("widget.label")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text(name)
                .font(.footnote.weight(.bold))
                .lineLimit(2)
                .truncationMode(.tail)
            Spacer()
            daysText(days)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(color(for: days))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding()
    }

    private var empty: some View {
        VStack(spacing: 6) {
            Image(systemName: "shield.checkered")
                .font(.title3)
                .foregroundStyle(.secondary)
            Text("widget.empty")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private func daysText(_ days: Int) -> Text {
        switch WidgetDaysDisplay.state(daysRemaining: days) {
        case .expired:        return Text("widget.expired")
        case .today:          return Text("widget.today")
        case .days(let days): return Text("widget.days \(days)")
        }
    }

    private func color(for days: Int) -> Color {
        if days < 0 { return .secondary }   // abgelaufen: grau, kein falscher Alarm
        if days <= 7 { return .red }
        if days <= 30 { return .orange }
        return .primary
    }

    /// Gleiche Kalendertag-Logik wie `WarrantyMath.daysRemaining` (Mini-Kopie —
    /// kein App-Code im Widget-Target).
    private func daysRemaining(until end: Date, now: Date, calendar: Calendar) -> Int {
        let start = calendar.startOfDay(for: now)
        let target = calendar.startOfDay(for: end)
        return calendar.dateComponents([.day], from: start, to: target).day ?? 0
    }
}

struct BelegtresorWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SharedStore.widgetKind, provider: BelegtresorProvider()) { entry in
            BelegtresorWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("widget.name")
        .description("widget.description")
        .supportedFamilies([.systemSmall])
    }
}
