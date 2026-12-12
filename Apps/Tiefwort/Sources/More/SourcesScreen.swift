import SwiftUI
import LotCore

/// Quellen & Lizenzen: Wörterbuchdaten (Wiktionary, CC BY-SA 4.0), Häufigkeiten, Schrift (OFL), Verfahren.
struct SourcesScreen: View {
    @EnvironmentObject private var logbook: Logbook
    @State private var fontLicenseOpen = false

    var body: some View {
        ChartPage {
            PageScroll {
                ReadingColumn(width: 640) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Lingo.t("sources.title"))
                            .font(Letter.display(34))
                            .padding(.top, 12)
                        block(Lingo.t("sources.words.caption"), Lingo.t("sources.words.body"))
                            .accessibilityIdentifier("sources.words")
                        if let wordData = ShoreLinks.wordData {
                            Link(Lingo.t("sources.words.download"), destination: wordData)
                                .font(Letter.serifStrong(16))
                                .foregroundStyle(ChartHue.deep)
                                .accessibilityIdentifier("sources.words.download")
                                .padding(.top, 10)
                        }
                        ShareLink(items: logbook.shelf.openWordFiles) {
                            Text(Lingo.t("sources.words.export"))
                                .font(Letter.serifStrong(16))
                                .foregroundStyle(ChartHue.deep)
                        }
                        .accessibilityIdentifier("sources.words.export")
                        .padding(.top, 10)
                        if let attribution = logbook.shelf.bundledText("ATTRIBUTION", "txt") {
                            Text(attribution)
                                .font(Letter.sounding(11))
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 10)
                        }
                        block(Lingo.t("sources.method.caption"), Lingo.t("sources.method.body"))
                        block(Lingo.t("sources.font.caption"), Lingo.t("sources.font.body"))
                        DisclosureGroup(isExpanded: $fontLicenseOpen) {
                            Text(logbook.shelf.bundledText("Fraunces-OFL", "txt") ?? "SIL Open Font License 1.1")
                                .font(Letter.sounding(10))
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 8)
                        } label: {
                            Text(Lingo.t("sources.font.license")).font(Letter.serif(15))
                        }
                        .tint(ChartHue.deep)
                        .padding(.top, 8)
                        block(Lingo.t("sources.code.caption"), Lingo.t("sources.code.body"))
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 30)
                }
            }
        }
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func block(_ caption: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Hairline(color: ChartHue.ink)
            LegendCaption(text: caption, tint: ChartHue.ink)
            Text(body)
                .font(Letter.serif(16))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 24)
    }
}

/// Merkliste (Pro).
struct BookmarkScreen: View {
    @EnvironmentObject private var logbook: Logbook
    @EnvironmentObject private var kasse: Kasse
    @EnvironmentObject private var helm: Helm

    var body: some View {
        ChartPage {
            PageScroll {
                ReadingColumn {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Lingo.t("bookmarks.title"))
                            .font(Letter.display(34))
                            .padding(.top, 12)
                            .padding(.bottom, 12)
                        if !kasse.isPro {
                            Button(Lingo.t("bookmarks.pro")) { helm.proDoor = .feature }
                                .buttonStyle(StampButton(filled: false))
                        } else if logbook.bookmarkedEntries.isEmpty {
                            Text(Lingo.t("bookmarks.empty")).font(Letter.serif(17))
                        } else if let world = logbook.world {
                            ForEach(logbook.bookmarkedEntries) { entry in
                                NavigationLink {
                                    WordCardScreen(entryID: entry.id)
                                } label: {
                                    VStack(alignment: .leading, spacing: 0) {
                                        Hairline()
                                        GlossPage(entry: entry, world: world, headSize: 28, full: false)
                                            .padding(.vertical, 14)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 30)
                }
            }
        }
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }
}
