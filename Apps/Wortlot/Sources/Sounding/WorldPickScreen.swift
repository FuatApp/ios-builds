import SwiftUI
import LotCore

/// Erststart: Wortwelt wählen, ein Satz zum Verfahren, dann loten.
struct WorldPickScreen: View {
    @EnvironmentObject private var logbook: Logbook
    @EnvironmentObject private var helm: Helm
    @State private var picked: WordWorld = (Locale.preferredLanguages.first ?? "en").hasPrefix("de") ? .de : .en

    var body: some View {
        ChartPage {
            ScrollView {
                ReadingColumn(width: 560) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top) {
                            PlumbGlyph().frame(width: 14, height: 120)
                            Spacer()
                            Text(verbatim: "0 · 5 · 10 · 20 · 50")
                                .font(Letter.sounding(11))
                                .foregroundStyle(ChartHue.faint)
                                .accessibilityHidden(true)
                        }
                        .padding(.top, 24)
                        Text(verbatim: "Wortlot")
                            .font(Letter.display(54))
                            .padding(.top, 18)
                        Text(Lingo.t("pick.question"))
                            .font(Letter.serifItalic(22))
                            .foregroundStyle(ChartHue.pencil)
                            .padding(.top, 4)
                        Text(Lingo.t("pick.method"))
                            .font(Letter.serif(17))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 20)
                        LegendCaption(text: Lingo.t("pick.world.caption"))
                            .padding(.top, 34)
                            .padding(.bottom, 8)
                        Hairline()
                        ForEach(WordWorld.allCases) { world in
                            worldRow(world)
                            Hairline()
                        }
                        Button {
                            logbook.choose(picked)
                            helm.startSounding(picked)
                        } label: {
                            Text(Lingo.t("pick.start"))
                        }
                        .buttonStyle(StampButton())
                        .accessibilityIdentifier("pick.start")
                        .padding(.top, 30)
                        Text(Lingo.t("pick.free"))
                            .font(Letter.serif(14))
                            .foregroundStyle(ChartHue.faint)
                            .padding(.top, 10)
                            .padding(.bottom, 30)
                    }
                    .padding(.horizontal, 24)
                }
            }
        }
    }

    private func worldRow(_ world: WordWorld) -> some View {
        Button {
            picked = world
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(picked == world ? "●" : "○")
                    .font(Letter.sounding(16))
                    .foregroundStyle(picked == world ? ChartHue.pencil : ChartHue.faint)
                VStack(alignment: .leading, spacing: 3) {
                    Text(Lingo.t(world == .de ? "world.de.name" : "world.en.name"))
                        .font(Letter.serifStrong(24))
                    Text(Lingo.t(world == .de ? "world.de.line" : "world.en.line"))
                        .font(Letter.serif(15))
                        .foregroundStyle(ChartHue.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pick.world." + world.rawValue)
        .accessibilityAddTraits(picked == world ? .isSelected : [])
    }
}
