import WidgetKit
import SwiftUI

/// Liest die Monats-Rücklage aus dem geteilten App-Group-Store (von der App geschrieben, §10).
struct SideLedgerEntry: TimelineEntry {
    let date: Date
    let data: WidgetData
}

struct SideLedgerProvider: TimelineProvider {
    /// Demo-Daten für Placeholder/Snapshot (1.234,00 €).
    private var demoData: WidgetData {
        WidgetData(setAsideCents: 123_400,
                   yoursCents: 287_600,
                   monthLabel: Date.now.formatted(.dateTime.month(.wide).year()),
                   currencyCode: "EUR")
    }

    func placeholder(in context: Context) -> SideLedgerEntry {
        SideLedgerEntry(date: .now, data: demoData)
    }

    func getSnapshot(in context: Context, completion: @escaping (SideLedgerEntry) -> Void) {
        completion(SideLedgerEntry(date: .now, data: context.isPreview ? demoData : SharedStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SideLedgerEntry>) -> Void) {
        // Ein Eintrag, kein eigener Reload — die App stößt Updates über WidgetCenter an (§10).
        let entry = SideLedgerEntry(date: .now, data: SharedStore.load())
        completion(Timeline(entries: [entry], policy: .never))
    }
}

struct SideLedgerWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SideLedgerEntry

    // Farben passend zur App (Widget hat keine AppConfig).
    private let accent = Color(red: 0.10, green: 0.42, blue: 0.34)
    private let accentSecondary = Color(red: 0.76, green: 0.60, blue: 0.20)

    private var monthLabel: String {
        entry.data.monthLabel.isEmpty
            ? Date.now.formatted(.dateTime.month(.wide).year())
            : entry.data.monthLabel
    }

    private func currency(_ cents: Int) -> String {
        (Decimal(cents) / 100).formatted(.currency(code: entry.data.currencyCode))
    }

    var body: some View {
        switch family {
        case .systemSmall: small
        default: medium
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("widget.setAside")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(currency(entry.data.setAsideCents))
                .font(.system(.title2, design: .rounded, weight: .bold))
                .foregroundStyle(accent)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Spacer()
            Text(monthLabel)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding()
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("widget.setAside")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(currency(entry.data.setAsideCents))
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(accent)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("widget.yours")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(currency(entry.data.yoursCents))
                        .font(.system(.title3, design: .rounded, weight: .semibold))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                }
            }
            splitBar
            Text(monthLabel)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    /// Mini-Balken Rücklage vs. „gehört dir".
    private var splitBar: some View {
        GeometryReader { geo in
            let setAside = max(0, entry.data.setAsideCents)
            let yours = max(0, entry.data.yoursCents)
            let total = max(1, setAside + yours)
            let setAsideWidth = geo.size.width * CGFloat(setAside) / CGFloat(total)
            HStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(accentSecondary)
                    .frame(width: max(setAside > 0 ? 4 : 0, setAsideWidth))
                RoundedRectangle(cornerRadius: 2)
                    .fill(accent.opacity(0.35))
            }
        }
        .frame(height: 6)
    }
}

struct SideLedgerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SharedStore.widgetKind, provider: SideLedgerProvider()) { entry in
            SideLedgerWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("widget.name")
        .description("widget.description")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
