import SwiftUI
import WidgetKit
import LotCore

@main
struct WortlotWidgetBundle: WidgetBundle {
    var body: some Widget {
        TideWordWidget()
    }
}

/// Tageswort auf Home- und Sperrbildschirm. Gratis, nie Werbung. Pro: wechselt über den Tag.
struct TideWordWidget: Widget {
    let kind = "WortlotTideWord"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TideWordClock()) { moment in
            TideWordFace(moment: moment)
        }
        .configurationDisplayName(Lingo.t("slip.gallery.name"))
        .description(Lingo.t("slip.gallery.text"))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct TideWordMoment: TimelineEntry {
    let date: Date
    let word: SlipWord?
}

/// Liest den Zettel der App (App Group) und das Lexikon aus dem eigenen Bundle.
struct TideWordClock: TimelineProvider {
    func placeholder(in context: Context) -> TideWordMoment {
        TideWordMoment(date: Date(), word: SlipWord(id: "", headword: Lingo.t("slip.sample.word"), kind: Lingo.t("slip.sample.kind"),
                                                    meaning: Lingo.t("slip.sample.meaning"), edgeRank: 0))
    }

    func getSnapshot(in context: Context, completion: @escaping (TideWordMoment) -> Void) {
        let slip = LotSlip.read()
        let entries = slip.map { StockShelf.gloss($0.world, in: .main) } ?? []
        completion(moment(at: Date(), slip: slip, entries: entries) ?? placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TideWordMoment>) -> Void) {
        let now = Date()
        let calendar = Calendar.current
        let midnight = calendar.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime)
            ?? now.addingTimeInterval(86_400)
        let slip = LotSlip.read()
        let entries = slip.map { StockShelf.gloss($0.world, in: .main) } ?? []
        var moments: [TideWordMoment] = [moment(at: now, slip: slip, entries: entries) ?? TideWordMoment(date: now, word: nil)]
        if let slip, slip.rotates {
            // Pro: jede volle Stunde neu, der Zettel verteilt die Tageswörter über den Tag.
            var hour = calendar.dateInterval(of: .hour, for: now)?.end ?? now.addingTimeInterval(3_600)
            while hour < midnight {
                if let next = moment(at: hour, slip: slip, entries: entries) { moments.append(next) }
                hour = hour.addingTimeInterval(3_600)
            }
        }
        completion(Timeline(entries: moments, policy: .after(midnight)))
    }

    private func moment(at date: Date, slip: LotSlip?, entries: [GlossEntry]) -> TideWordMoment? {
        guard let slip else { return nil }
        let day = LotDay.number(of: date)
        let hour = Calendar.current.component(.hour, from: date)
        guard let id = slip.wordID(day: day, hour: hour) else { return TideWordMoment(date: date, word: nil) }
        let entry = entries.first { $0.id == id && $0.safe }
        return TideWordMoment(date: date, word: entry.map { SlipWord(entry: $0, world: slip.world, edgeRank: slip.edgeRank) })
    }
}

struct TideWordFace: View {
    @Environment(\.widgetFamily) private var family
    let moment: TideWordMoment

    var body: some View {
        face
            .widgetURL(moment.word?.link ?? URL(string: "wortlot://w/"))
            .containerBackground(for: .widget) {
                ChartHue.water
            }
    }

    @ViewBuilder
    private var face: some View {
        switch family {
        case .systemMedium:
            SlipFace(shape: .medium, word: moment.word)
        case .accessoryRectangular:
            SlipFace(shape: .rectangular, word: moment.word)
        case .accessoryInline:
            SlipFace(shape: .inline, word: moment.word)
        default:
            SlipFace(shape: .small, word: moment.word)
        }
    }
}
