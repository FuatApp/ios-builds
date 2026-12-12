import SwiftUI
import LotCore

/// Wortkarte: der ganze Eintrag, „kannte ich schon“ und Merkliste (Pro). Banner unten (nur gratis).
struct WordCardScreen: View {
    @EnvironmentObject private var logbook: Logbook
    @EnvironmentObject private var kasse: Kasse
    @EnvironmentObject private var inserat: Inserat
    @EnvironmentObject private var helm: Helm
    let entryID: String
    @State private var confirmKnown = false

    var body: some View {
        ChartPage {
            PageScroll {
                ReadingColumn {
                    if let world = logbook.world, let entry = logbook.entry(entryID) {
                        VStack(alignment: .leading, spacing: 0) {
                            LegendCaption(text: Lingo.t("word.caption"))
                                .padding(.top, 12)
                            Hairline(color: ChartHue.ink).padding(.top, 8)
                            GlossPage(entry: entry, world: world, headSize: 50)
                                .padding(18)
                                .background(ChartHue.leaf)
                                .padding(.bottom, 14)
                                .accessibilityIdentifier("word.page")
                            Hairline()
                            status(entry, world: world)
                            controls(entry)
                            if let source = entry.src {
                                Text(Lingo.f("word.source", URL(string: source)?.host ?? source))
                                    .font(Letter.serif(12))
                                    .foregroundStyle(ChartHue.faint)
                                    .padding(.top, 18)
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.bottom, 24)
                    } else {
                        Text(Lingo.t("word.missing"))
                            .font(Letter.serif(17))
                            .padding(24)
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                InseratBanner()
            }
        }
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            // Aus dem Widget geöffnet liegt die Karte als Blatt: dann kein Hinweis darüber, „Heute“ holt ihn nach.
            guard helm.wordLink == nil || logbook.state.adNoticeSeen else { return }
            inserat.arrive(isPro: kasse.isPro, settled: kasse.settled, noticeSeen: logbook.state.adNoticeSeen)
        }
    }

    private func status(_ entry: GlossEntry, world: WordWorld) -> some View {
        let card = logbook.boxes(in: world).cards[entry.id]
        return HStack(alignment: .firstTextBaseline) {
            Text(statusLine(card))
                .font(Letter.sounding(12))
                .foregroundStyle(ChartHue.faint)
            Spacer()
        }
        .padding(.vertical, 12)
    }

    private func statusLine(_ card: RecallCard?) -> String {
        guard let card else { return Lingo.t("word.status.new") }
        if card.box >= RecallBoxes.seatedFrom { return Lingo.t("word.status.seated") }
        let wait = max(0, card.dueDay - logbook.today)
        if wait == 1 { return Lingo.f("word.status.tomorrow", card.box) }
        return wait == 0 ? Lingo.t("word.status.due") : Lingo.f("word.status.box", card.box, wait)
    }

    private func controls(_ entry: GlossEntry) -> some View {
        VStack(spacing: 10) {
            Button(Lingo.t("word.known")) { confirmKnown = true }
                .buttonStyle(StampButton(filled: false))
                .accessibilityIdentifier("word.known")
                .confirmationDialog(Lingo.t("word.known.ask"), isPresented: $confirmKnown, titleVisibility: .visible) {
                    Button(Lingo.t("word.known.yes")) { logbook.markKnown(entry.id) }
                    Button(Lingo.t("common.cancel"), role: .cancel) {}
                }
            Button {
                if kasse.isPro {
                    logbook.toggleBookmark(entry.id)
                } else {
                    helm.proDoor = .feature
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: logbook.isBookmarked(entry.id) ? "bookmark.fill" : "bookmark")
                    Text(Lingo.t(logbook.isBookmarked(entry.id) ? "word.bookmarked" : "word.bookmark") + (kasse.isPro ? "" : " · Pro"))
                }
            }
            .buttonStyle(StampButton(filled: false, tint: ChartHue.pencil))
            .accessibilityIdentifier("word.bookmark")
        }
        .padding(.top, 6)
    }
}
