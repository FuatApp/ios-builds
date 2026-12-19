import WidgetKit
import SwiftUI
import UIKit

/// Parkplatz (gratis): wo und seit wann geparkt. Fehlt der Standort (Hintergrund-Abruf beim
/// Fahrtende gescheitert), bittet das Widget ruhig ums Antippen → `abfahrt://parking/save`.
struct ParkingEntry: TimelineEntry {
    let date: Date
    let spot: ParkSpot?
    var reminder: ParkingReminder?
    var design: WidgetDesign = .initial(for: WidgetKind.parking)
    var photo: UIImage?
}

struct ParkingProvider: TimelineProvider {
    func placeholder(in context: Context) -> ParkingEntry {
        ParkingEntry(date: .now, spot: Self.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (ParkingEntry) -> Void) {
        let store = SharedStore.shared
        let spot = store.parkSpot
        if context.isPreview {
            completion(ParkingEntry(date: .now, spot: spot ?? Self.sample, reminder: store.parkingReminder))
        } else {
            let design = store.resolvedDesign(kind: WidgetKind.parking)
            completion(ParkingEntry(date: .now, spot: spot, reminder: store.parkingReminder,
                                    design: design, photo: designPhoto(design)))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ParkingEntry>) -> Void) {
        let store = SharedStore.shared
        store.markWidgetSeen(kind: WidgetKind.parking)
        let now = Date()
        let spot = store.parkSpot
        let reminder = store.parkingReminder
        let design = store.resolvedDesign(kind: WidgetKind.parking)
        let photo = designPhoto(design)
        // Klapp-/Segmentziffern können keinen selbstlaufenden Zeittext, darum echte Einträge:
        // minütlich, solange eine Parkzeit läuft, sonst alle 5 Minuten; stündlich neu lesen.
        // Ohne gesicherten Platz und ohne Parkzeit ändert sich nichts, dann reicht ein Eintrag.
        let hasSpot = spot != nil && spot?.needsLocation != true
        let running = reminder.map { $0.endsAt > now } ?? false
        let step: TimeInterval = running ? 60 : 300
        let count = (hasSpot || running) ? Int(3_600 / step) : 1
        var entries = (0..<count).map { index in
            ParkingEntry(date: now.addingTimeInterval(Double(index) * step), spot: spot, reminder: reminder,
                         design: design, photo: photo)
        }
        // Zum Ablauf der Parkzeit wechselt die Anzeige auf „abgelaufen".
        if let reminder, reminder.endsAt > now, reminder.endsAt < now.addingTimeInterval(3_600) {
            entries.append(ParkingEntry(date: reminder.endsAt, spot: spot, reminder: reminder,
                                        design: design, photo: photo))
            entries.sort { $0.date < $1.date }
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(3_600))))
    }

    static let sample = ParkSpot(parkedAt: Date().addingTimeInterval(-47 * 60),
                                 coordinate: Coordinate(latitude: 52.52, longitude: 13.40),
                                 placeName: "Torstraße 12", accuracyMeters: 8)
}

struct ParkingWidgetView: View {
    let entry: ParkingEntry
    @Environment(\.widgetFamily) private var family

    private var link: URL {
        guard let spot = entry.spot else { return DeepLink.parking }
        return spot.needsLocation ? DeepLink.parkingSave : DeepLink.parking
    }

    private var placeText: String {
        guard let spot = entry.spot else { return L("parking.none") }
        if spot.needsLocation { return L("parking.tapToSave") }
        if let name = spot.placeName, !name.isEmpty { return name }
        return L("parking.saved")
    }

    var body: some View {
        content
            .widgetURL(link)
            .designBackground(family, design: entry.design, photo: entry.photo)
    }

    /// Läuft als Zeittext von selbst herunter; nach Ablauf „abgelaufen" (eigener Timeline-Eintrag).
    private func countdownText(_ reminder: ParkingReminder) -> Text {
        if reminder.isExpired(at: entry.date) { return Text(L("parking.reminder.expired")) }
        return Text(timerInterval: entry.date...reminder.endsAt, countsDown: true)
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "parkingsign").font(.system(size: 15, weight: .bold)).widgetAccentable()
                    if let spot = entry.spot, !spot.needsLocation {
                        Text(Fmt.shortTime(spot.parkedAt))
                            .font(.system(size: 11, weight: .semibold))
                            .monospacedDigit()
                            .minimumScaleFactor(0.6)
                    } else {
                        Image(systemName: "hand.tap").font(.system(size: 11))
                    }
                }
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label(L("parking.label"), systemImage: "parkingsign")
                    .font(.caption.weight(.semibold))
                    .widgetAccentable()
                Text(placeText).font(.headline).lineLimit(1)
                if let reminder = entry.reminder {
                    countdownText(reminder).font(.caption).monospacedDigit()
                } else if let spot = entry.spot, !spot.needsLocation {
                    Text(LF("parking.since", Fmt.shortTime(spot.parkedAt)))
                        .font(.caption).monospacedDigit()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            FaceView(face: entry.design.face, accent: entry.design.accent.color,
                     content: .parking(spot: entry.spot, reminder: entry.reminder, now: entry.date))
        }
    }
}

struct ParkingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.parking, provider: ParkingProvider()) { entry in
            ParkingWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("widget.parking.name"))
        .description(Text("widget.parking.description"))
        .supportedFamilies(Families.carAndLock)
        .contentMarginsDisabled()
        .containerBackgroundRemovable(false)
    }
}
