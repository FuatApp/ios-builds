import WidgetKit
import SwiftUI

/// Widget „Wie geht's dem Starter?" (systemSmall + systemMedium, free).
/// Liest den Starter-Zustand aus dem App-Group-Store (von der App geschrieben) und
/// rechnet die Stimmung SELBST über den geteilten `StarterMood`-Code — Timeline-Einträge
/// liegen genau auf den Stimmungs-Wechselzeitpunkten.
struct DoughyEntry: TimelineEntry {
    let date: Date
    let data: WidgetData
}

struct DoughyProvider: TimelineProvider {
    func placeholder(in context: Context) -> DoughyEntry {
        DoughyEntry(
            date: .now,
            data: WidgetData(
                name: "Herbert",
                lastFedAt: Calendar.current.date(byAdding: .hour, value: -4, to: .now),
                intervalHours: 24,
                locationRaw: StarterLocation.counter.rawValue,
                birthday: Calendar.current.date(byAdding: .year, value: -2, to: .now),
                jarStyleRaw: "cloth"
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (DoughyEntry) -> Void) {
        completion(DoughyEntry(date: .now, data: SharedStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DoughyEntry>) -> Void) {
        let data = SharedStore.load()
        var entries = [DoughyEntry(date: .now, data: data)]
        // Ein Eintrag pro Stimmungs-Wechsel + Mitternacht (Geburtstage kippen dort).
        var dates = data.moodTransitionDates(after: .now)
        let calendar = Calendar.current
        if let midnight = calendar.date(byAdding: .day, value: 1,
                                        to: calendar.startOfDay(for: .now)) {
            dates.append(midnight)
        }
        for date in dates.sorted().prefix(8) {
            entries.append(DoughyEntry(date: date, data: data))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct DoughyWidgetView: View {
    let entry: DoughyEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let name = entry.data.name,
           let mood = entry.data.mood(at: entry.date),
           let nextFeed = entry.data.nextFeedDate() {
            switch family {
            case .systemMedium:
                medium(name: name, mood: mood, nextFeed: nextFeed,
                       jarStyleRaw: entry.data.jarStyleRaw)
            default:
                small(name: name, mood: mood, nextFeed: nextFeed,
                      jarStyleRaw: entry.data.jarStyleRaw)
            }
        } else {
            empty
        }
    }

    // MARK: - Layouts

    private func small(name: String, mood: StarterMood.Mood, nextFeed: Date,
                       jarStyleRaw: String) -> some View {
        VStack(spacing: 4) {
            WidgetJarFace(mood: mood, jarStyleRaw: jarStyleRaw)
                .frame(width: 54, height: 66)
            Text(verbatim: name)
                .font(.footnote.weight(.bold))
                .lineLimit(1)
            feedLine(mood: mood, nextFeed: nextFeed)
                .font(.caption2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func medium(name: String, mood: StarterMood.Mood, nextFeed: Date,
                        jarStyleRaw: String) -> some View {
        HStack(spacing: 14) {
            WidgetJarFace(mood: mood, jarStyleRaw: jarStyleRaw)
                .frame(width: 74, height: 92)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: name)
                    .font(.headline.weight(.bold))
                    .lineLimit(1)
                Text(moodKey(mood))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                feedLine(mood: mood, nextFeed: nextFeed)
                    .font(.footnote)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    private var empty: some View {
        VStack(spacing: 6) {
            WidgetJarFace(mood: .content, jarStyleRaw: "classic")
                .frame(width: 44, height: 54)
                .opacity(0.4)
            Text("widget.empty")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Texte

    @ViewBuilder
    private func feedLine(mood: StarterMood.Mood, nextFeed: Date) -> some View {
        if mood == .sleeping {
            Text("widget.sleeping")
                .foregroundStyle(.secondary)
        } else if entry.date >= nextFeed {
            Text("widget.hungry")
                .foregroundStyle(.orange)
                .fontWeight(.bold)
        } else {
            // Zählt live herunter, ohne dass die Timeline neu laden muss.
            Text("widget.feedIn \(Text(nextFeed, style: .relative))")
                .foregroundStyle(.secondary)
        }
    }

    private func moodKey(_ mood: StarterMood.Mood) -> LocalizedStringKey {
        // Fester String → Key (Konvention: nie interpoliert bauen).
        let key: String = mood.localizedKey
        return LocalizedStringKey(key)
    }
}

/// Vereinfachte, statische Glas-Variante fürs Widget — Mini-Kopie der App-Optik
/// (kein App-Code im Widget-Target außer den bewusst geteilten Dateien).
struct WidgetJarFace: View {
    let mood: StarterMood.Mood
    /// Glas-Look (gekauftes „Outfit" erscheint auch auf dem Homescreen — Pro-Anreiz).
    var jarStyleRaw: String = "classic"

    private var lidColor: Color {
        switch jarStyleRaw {
        case "cloth": return Color(red: 0.31, green: 0.58, blue: 0.54)   // Tuch: Blaugrün
        case "modern": return Color(red: 0.72, green: 0.45, blue: 0.20)  // Bügelglas: Kruste
        default: return Color.primary.opacity(0.35)                       // Metalldeckel
        }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let ink = Color(red: 0.36, green: 0.26, blue: 0.16)
            let dough = Color(red: 0.93, green: 0.87, blue: 0.74)

            ZStack {
                // Glas.
                RoundedRectangle(cornerRadius: w * 0.18, style: .continuous)
                    .fill(Color.white.opacity(0.15))
                    .overlay(
                        RoundedRectangle(cornerRadius: w * 0.18, style: .continuous)
                            .stroke(Color.primary.opacity(0.3), lineWidth: 1.5)
                    )
                    .frame(width: w, height: h * 0.82)
                    .offset(y: h * 0.09)
                // Deckel (Farbe folgt dem Glas-Look).
                Capsule()
                    .fill(lidColor)
                    .frame(width: w * 0.8, height: h * 0.09)
                    .offset(y: -h * 0.38)
                // Teig.
                RoundedRectangle(cornerRadius: w * 0.14, style: .continuous)
                    .fill(dough)
                    .frame(width: w * 0.86, height: h * fillFraction)
                    .offset(y: h * (0.48 - fillFraction / 2))
                // Gesicht.
                face(w: w, h: h, ink: ink)
                if mood == .sleeping {
                    Text(verbatim: "z z")
                        .font(.system(size: w * 0.22, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.35, green: 0.42, blue: 0.68))
                        .offset(x: w * 0.28, y: -h * 0.28)
                }
            }
            .frame(width: w, height: h)
        }
    }

    private var fillFraction: CGFloat {
        switch mood {
        case .bubbly, .birthday: return 0.55
        case .content: return 0.48
        case .peckish: return 0.40
        case .hungry: return 0.33
        case .starving: return 0.26
        case .sleeping: return 0.45
        }
    }

    private func face(w: CGFloat, h: CGFloat, ink: Color) -> some View {
        let faceY = h * (0.48 - fillFraction / 2) + h * 0.02
        let eyeDX = w * 0.16
        return ZStack {
            if mood == .sleeping {
                sleepEye(w: w, ink: ink).offset(x: -eyeDX, y: faceY)
                sleepEye(w: w, ink: ink).offset(x: eyeDX, y: faceY)
            } else if mood == .starving {
                Text(verbatim: "×")
                    .font(.system(size: w * 0.2, weight: .bold))
                    .foregroundStyle(ink)
                    .offset(x: -eyeDX, y: faceY)
                Text(verbatim: "×")
                    .font(.system(size: w * 0.2, weight: .bold))
                    .foregroundStyle(ink)
                    .offset(x: eyeDX, y: faceY)
            } else {
                Circle().fill(ink)
                    .frame(width: w * 0.1)
                    .offset(x: -eyeDX, y: faceY)
                Circle().fill(ink)
                    .frame(width: w * 0.1)
                    .offset(x: eyeDX, y: faceY)
            }
            mouth(w: w, ink: ink)
                .offset(y: faceY + h * 0.11)
        }
    }

    private func sleepEye(w: CGFloat, ink: Color) -> some View {
        Capsule().fill(ink).frame(width: w * 0.14, height: 1.6)
    }

    @ViewBuilder
    private func mouth(w: CGFloat, ink: Color) -> some View {
        switch mood {
        case .bubbly, .birthday:
            Circle()
                .trim(from: 0.05, to: 0.45)
                .stroke(ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .frame(width: w * 0.22)
        case .content:
            Circle()
                .trim(from: 0.12, to: 0.38)
                .stroke(ink, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                .frame(width: w * 0.18)
        case .peckish, .sleeping:
            Capsule().fill(ink).frame(width: w * 0.1, height: 1.6)
        case .hungry, .starving:
            Circle()
                .trim(from: 0.58, to: 0.92)
                .stroke(ink, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                .frame(width: w * 0.16)
        }
    }
}

struct DoughyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SharedStore.widgetKind, provider: DoughyProvider()) { entry in
            DoughyWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("widget.name")
        .description("widget.description")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
