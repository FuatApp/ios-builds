import SwiftUI
import LotCore

/// Was ein Widget über ein Wort wissen muss.
struct SlipWord: Equatable {
    let id: String
    let headword: String
    let kind: String
    let meaning: String
    let edgeRank: Int

    init(id: String, headword: String, kind: String, meaning: String, edgeRank: Int) {
        self.id = id
        self.headword = headword
        self.kind = kind
        self.meaning = meaning
        self.edgeRank = edgeRank
    }

    init(entry: GlossEntry, world: WordWorld, edgeRank: Int) {
        self.init(id: entry.id, headword: WordFacts.headline(entry, world: world), kind: WordFacts.kindLine(entry, world: world),
                  meaning: entry.def, edgeRank: edgeRank)
    }

    var link: URL? { URL(string: "wortlot://w/" + (id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id)) }
}

/// Anzeigeformen eines Eintrags (Artikel, Wortart) für App und Widget.
enum WordFacts {
    /// Stichwort, im Deutschen mit Artikel bei Nomen („die Ambiguität“).
    static func headline(_ entry: GlossEntry, world: WordWorld) -> String {
        guard world == .de, let article = article(entry.g) else { return entry.w }
        return article + " " + entry.w
    }

    static func article(_ gender: String?) -> String? {
        let raw = (gender ?? "").lowercased().replacingOccurrences(of: " ", with: "")
        // Schwankendes Genus wie „der/das“ bleibt so stehen.
        if raw.contains("/"), raw.split(separator: "/").allSatisfy({ ["der", "die", "das"].contains(String($0)) }) {
            return raw
        }
        switch raw {
        case "m", "der", "masc", "masculine": return "der"
        case "f", "die", "fem", "feminine": return "die"
        case "n", "das", "neut", "neuter": return "das"
        default: return nil
        }
    }

    /// Wortart in der Sprache der App, unbekannte Kürzel unverändert.
    static func kindLine(_ entry: GlossEntry, world: WordWorld) -> String {
        let key = "pos." + entry.pos.lowercased().replacingOccurrences(of: " ", with: "")
        let text = Lingo.t(key)
        return text == key ? entry.pos : text
    }
}

enum SlipShape: CaseIterable {
    case small
    case medium
    case rectangular
    case inline
}

/// Ein Widget-Gesicht. `tinted` = Sperrbildschirm (Systemfarben statt eigener Palette).
struct SlipFace: View {
    let shape: SlipShape
    let word: SlipWord?

    var body: some View {
        switch shape {
        case .small: smallFace
        case .medium: mediumFace
        case .rectangular: rectangularFace
        case .inline: inlineFace
        }
    }

    private var emptyLine: String { Lingo.t("slip.empty") }

    private var smallFace: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                PlumbGlyph().frame(width: 8, height: 18)
                Text(Lingo.t("slip.title").uppercased())
                    .font(Letter.caps(9)).tracking(1.2).foregroundStyle(ChartHue.faint)
            }
            Spacer(minLength: 0)
            Text(word?.headword ?? emptyLine)
                .font(word == nil ? Letter.serif(15) : Letter.display(24))
                .foregroundStyle(ChartHue.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.55)
            if let word {
                Text(word.kind).font(Letter.serifItalic(12)).foregroundStyle(ChartHue.pencil).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var mediumFace: some View {
        HStack(alignment: .top, spacing: 12) {
            PlumbGlyph().frame(width: 10, height: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text(Lingo.t("slip.title").uppercased())
                    .font(Letter.caps(9)).tracking(1.2).foregroundStyle(ChartHue.faint)
                Text(word?.headword ?? emptyLine)
                    .font(word == nil ? Letter.serif(16) : Letter.display(26))
                    .foregroundStyle(ChartHue.ink).lineLimit(1).minimumScaleFactor(0.5)
                if let word {
                    Text(word.kind).font(Letter.serifItalic(12)).foregroundStyle(ChartHue.pencil).lineLimit(1)
                    Text(word.meaning).font(Letter.serif(13)).foregroundStyle(ChartHue.ink).lineLimit(3)
                        .minimumScaleFactor(0.85)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var rectangularFace: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(word?.headword ?? emptyLine)
                .font(Letter.serifHeavy(15)).lineLimit(1).minimumScaleFactor(0.6)
            if let word {
                Text(word.meaning).font(.system(size: 12)).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var inlineFace: some View {
        Text(word.map { Lingo.f("slip.inline", $0.headword) } ?? emptyLine)
    }
}

/// Die Lotleine als kleines Zeichen: Leine von oben, Gewicht unten.
struct PlumbGlyph: View {
    var body: some View {
        Canvas { context, size in
            let middle = size.width / 2
            var line = Path()
            line.move(to: CGPoint(x: middle, y: 0))
            line.addLine(to: CGPoint(x: middle, y: size.height * 0.62))
            context.stroke(line, with: .color(ChartHue.ink), lineWidth: 1)
            let weight = Path(roundedRect: CGRect(x: middle - size.width * 0.32, y: size.height * 0.6,
                                                  width: size.width * 0.64, height: size.height * 0.4),
                              cornerRadius: size.width * 0.3)
            context.fill(weight, with: .color(ChartHue.pencil))
        }
        .accessibilityHidden(true)
    }
}
