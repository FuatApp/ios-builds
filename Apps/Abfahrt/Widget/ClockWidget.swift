import WidgetKit
import SwiftUI
import UIKit

/// Uhr + Datum (gratis). 12/24 h nach `Settings.clockStyle`, „system" folgt der Region.
/// Aussehen kommt aus dem Widget-Studio (`WidgetDesign`).
struct ClockEntry: TimelineEntry {
    let date: Date
    let style: ClockStyle
    var design: WidgetDesign = .initial(for: WidgetKind.clock)
    var photo: UIImage?
}

struct ClockProvider: TimelineProvider {
    func placeholder(in context: Context) -> ClockEntry {
        ClockEntry(date: .now, style: .system)
    }

    func getSnapshot(in context: Context, completion: @escaping (ClockEntry) -> Void) {
        let store = SharedStore.shared
        if context.isPreview {
            completion(ClockEntry(date: .now, style: store.settings.clockStyle))
        } else {
            let design = store.resolvedDesign(kind: WidgetKind.clock)
            completion(ClockEntry(date: .now, style: store.settings.clockStyle,
                                  design: design, photo: designPhoto(design)))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ClockEntry>) -> Void) {
        let store = SharedStore.shared
        store.markWidgetSeen(kind: WidgetKind.clock)
        let style = store.settings.clockStyle
        // Entwurf und Foto nur einmal je Timeline lesen; alle Einträge teilen sich dasselbe Bild.
        let design = store.resolvedDesign(kind: WidgetKind.clock)
        let photo = designPhoto(design)
        let calendar = Calendar.current
        let now = Date()
        // Ein Eintrag je Minute für die nächste Stunde, jeweils genau auf der vollen Minute.
        let minuteStart = calendar.dateInterval(of: .minute, for: now)?.start ?? now
        var entries = [ClockEntry(date: now, style: style, design: design, photo: photo)]
        for offset in 1...60 {
            if let d = calendar.date(byAdding: .minute, value: offset, to: minuteStart) {
                entries.append(ClockEntry(date: d, style: style, design: design, photo: photo))
            }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct ClockWidgetView: View {
    let entry: ClockEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        FaceView(face: entry.design.face, accent: entry.design.accent.color,
                 content: .clock(date: entry.date, style: entry.style))
            .widgetURL(DeepLink.clock)
            .designBackground(family, design: entry.design, photo: entry.photo)
    }
}

struct ClockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.clock, provider: ClockProvider()) { entry in
            ClockWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("widget.clock.name"))
        .description(Text("widget.clock.description"))
        .supportedFamilies(Families.carOnly)
        // Hintergrund und Foto gehören zum Entwurf: Ränder selbst, das System soll ihn nicht entfernen.
        .contentMarginsDisabled()
        .containerBackgroundRemovable(false)
    }
}
