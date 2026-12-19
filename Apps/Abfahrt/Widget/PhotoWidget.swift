import WidgetKit
import SwiftUI
import UIKit

/// Foto (gratis mit 1 Bild; Pro: Rotation über bis zu 12 Bilder im eingestellten Intervall).
struct PhotoEntry: TimelineEntry {
    let date: Date
    let image: UIImage?
    /// true = es sind Fotos gewählt, aber das aktuelle ließ sich nicht laden.
    let missing: Bool
    var design: WidgetDesign = .initial(for: WidgetKind.photo)
    var style: ClockStyle = .system
}

struct PhotoProvider: TimelineProvider {
    func placeholder(in context: Context) -> PhotoEntry {
        PhotoEntry(date: .now, image: nil, missing: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (PhotoEntry) -> Void) {
        let names = SharedStore.shared.photoFiles
        let image = names.first.flatMap { PhotoLoader.load(named: $0) }
        let store = SharedStore.shared
        completion(PhotoEntry(date: .now, image: image, missing: !names.isEmpty && image == nil,
                              design: context.isPreview ? .initial(for: WidgetKind.photo)
                                                        : store.resolvedDesign(kind: WidgetKind.photo),
                              style: store.settings.clockStyle))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PhotoEntry>) -> Void) {
        let store = SharedStore.shared
        store.markWidgetSeen(kind: WidgetKind.photo)
        let now = Date()
        var names = store.photoFiles
        let rotation = max(15, store.settings.photoRotationMinutes)
        let design = store.resolvedDesign(kind: WidgetKind.photo)
        let style = store.settings.clockStyle

        // Uhr auf dem Foto (Pro): Minuten-Einträge wie beim Uhr-Widget. Jedes Bild wird nur einmal
        // geladen und von den Einträgen geteilt (bei mindestens 15 Minuten Wechsel höchstens 5 Bilder).
        if design.showsInfoOnPhoto, !names.isEmpty {
            names = Array(names.prefix(PhotoFiles.proLimit))
            let calendar = Calendar.current
            let minuteStart = calendar.dateInterval(of: .minute, for: now)?.start ?? now
            var loaded: [String: UIImage] = [:]
            var entries: [PhotoEntry] = []
            for offset in 0...60 {
                let date = offset == 0 ? now : (calendar.date(byAdding: .minute, value: offset, to: minuteStart) ?? now)
                let name = names[PhotoFiles.index(at: date, count: names.count, rotationMinutes: rotation)]
                if loaded[name] == nil { loaded[name] = PhotoLoader.load(named: name) }
                let image = loaded[name]
                entries.append(PhotoEntry(date: date, image: image, missing: image == nil, design: design, style: style))
            }
            completion(Timeline(entries: entries, policy: .atEnd))
            return
        }

        // Gratis: genau ein Bild, keine Rotation.
        guard store.isPro, names.count > 1 else {
            names = Array(names.prefix(PhotoFiles.freeLimit))
            let image = names.first.flatMap { PhotoLoader.load(named: $0) }
            let entry = PhotoEntry(date: now, image: image, missing: !names.isEmpty && image == nil,
                                   design: design, style: style)
            completion(Timeline(entries: [entry], policy: .after(now.addingTimeInterval(6 * 3_600))))
            return
        }

        names = Array(names.prefix(PhotoFiles.proLimit))
        // Einträge auf den Wechselzeitpunkten; höchstens 6 Bilder gleichzeitig im Speicher.
        let slotLength = Double(rotation * 60)
        let currentSlotStart = Date(timeIntervalSince1970:
            (now.timeIntervalSince1970 / slotLength).rounded(.down) * slotLength)
        var entries: [PhotoEntry] = []
        for step in 0..<min(6, names.count) {
            let date = step == 0 ? now : currentSlotStart.addingTimeInterval(Double(step) * slotLength)
            let idx = PhotoFiles.index(at: date, count: names.count, rotationMinutes: rotation)
            let image = PhotoLoader.load(named: names[idx])
            entries.append(PhotoEntry(date: date, image: image, missing: image == nil, design: design, style: style))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct PhotoWidgetView: View {
    let entry: PhotoEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let image = entry.image {
                Image(uiImage: image)
                    .resizable()
                    .widgetAccentedRenderingMode(.fullColor)
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .accessibilityLabel(Text("photo.a11y"))
                    .overlay {
                        Color.black.opacity(entry.design.effectiveDim(hasTextOnPhoto: entry.design.showsInfoOnPhoto))
                    }
                    .overlay {
                        if entry.design.showsInfoOnPhoto {
                            FaceView(face: entry.design.face, accent: entry.design.accent.color,
                                     content: .clock(date: entry.date, style: entry.style))
                        }
                    }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    GaugeLabel(text: L("photo.label"), symbol: "photo")
                    ScaleTicks(lit: 0)
                    Spacer(minLength: 0)
                    Text(L(entry.missing ? "photo.missing" : "photo.empty"))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(3)
                        .minimumScaleFactor(0.8)
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .widgetURL(DeepLink.photo)
        .dashBackground(family)
    }
}

struct PhotoWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.photo, provider: PhotoProvider()) { entry in
            PhotoWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("widget.photo.name"))
        .description(Text("widget.photo.description"))
        .supportedFamilies(Families.carOnly)
        // Foto füllt die Fläche selbst (eigene Ränder im Leerzustand) und ist der Inhalt —
        // das System darf es in CarPlay/StandBy nicht als „Hintergrund" entfernen.
        .contentMarginsDisabled()
        .containerBackgroundRemovable(false)
    }
}
