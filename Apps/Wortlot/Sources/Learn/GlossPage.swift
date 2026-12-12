import SwiftUI
import LotCore

/// Ein Eintrag als Wörterbuchseite: Stichwort, Wortart/Artikel, Bedeutung, Beispiel, Herkunft, Rang.
struct GlossPage: View {
    let entry: GlossEntry
    let world: WordWorld
    var headSize: CGFloat = 44
    var full = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.w)
                    .font(Letter.display(headSize))
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                Spacer(minLength: 8)
                Text(verbatim: "№ " + Lingo.count(entry.rank))
                    .font(Letter.sounding(11))
                    .foregroundStyle(ChartHue.faint)
                    .accessibilityLabel(Lingo.f("gloss.rank.a11y", Lingo.count(entry.rank)))
            }
            Text(kindLine)
                .font(Letter.serifItalic(16))
                .foregroundStyle(ChartHue.pencil)
            Text(entry.def)
                .font(Letter.serif(full ? 20 : 17))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
            if let example = entry.ex {
                Text(Lingo.f("gloss.example", example))
                    .font(Letter.serifItalic(full ? 17 : 15))
                    .foregroundStyle(ChartHue.ink.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(full ? nil : 2)
            }
            if full, let origin = entry.ety {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    LegendCaption(text: Lingo.t("gloss.origin"))
                    Text(origin)
                        .font(Letter.serif(14))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 6)
            }
        }
    }

    private var kindLine: String {
        let kind = WordFacts.kindLine(entry, world: world)
        guard world == .de, let article = WordFacts.article(entry.g) else { return kind }
        return article + " · " + kind
    }
}
