import SwiftUI
import LotCore

/// „Heute“: Tageswörter als Wörterbuchseiten, Abendrunde, aktiver Wortschatz. Banner unten (nur gratis).
struct TodayScreen: View {
    @EnvironmentObject private var logbook: Logbook
    @EnvironmentObject private var kasse: Kasse
    @EnvironmentObject private var inserat: Inserat
    @EnvironmentObject private var helm: Helm

    var body: some View {
        ChartPage {
            PageScroll {
                ReadingColumn {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        if let world = logbook.world, logbook.edge(in: world) != nil {
                            words(world)
                            ledger(world)
                        } else {
                            noSoundingYet
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 28)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                InseratBanner()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear(perform: greetBanner)
        .onChange(of: kasse.settled) { _, _ in greetBanner() }
        .onChange(of: helm.sounding) { _, _ in greetLater() }
        .onChange(of: helm.proDoor) { _, _ in greetLater() }
        .onChange(of: helm.wordLink) { _, _ in greetLater() }
        .onChange(of: helm.tab) { _, _ in greetBanner() }
    }

    /// Erst wenn das Blatt oder Vollbild ganz weg ist, sonst verschluckt iOS den Hinweis.
    private func greetLater() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 800_000_000)
            greetBanner()
        }
    }

    /// Banner (und beim ersten Mal der Hinweis) nur, wenn „Heute“ wirklich vorn ist, nie über Lotung, Duell oder Pro-Seite.
    private func greetBanner() {
        guard helm.tab == .today, helm.sounding == nil, helm.proDoor == nil, helm.wordLink == nil else { return }
        inserat.arrive(isPro: kasse.isPro, settled: kasse.settled, noticeSeen: logbook.state.adNoticeSeen)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            LegendCaption(text: LotDay.date(of: logbook.today).formatted(.dateTime.weekday(.wide).day().month(.wide)))
            Text(Lingo.t("today.title"))
                .font(Letter.display(40))
        }
        .padding(.top, 18)
        .padding(.bottom, 14)
    }

    @ViewBuilder
    private func words(_ world: WordWorld) -> some View {
        let entries = logbook.todayEntries(in: world)
        if entries.isEmpty {
            Text(Lingo.t("today.empty"))
                .font(Letter.serif(17))
                .padding(.vertical, 20)
        }
        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
            NavigationLink {
                WordCardScreen(entryID: entry.id)
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Hairline(color: index == 0 ? ChartHue.ink : ChartHue.hairline)
                    GlossPage(entry: entry, world: world, headSize: index == 0 ? 46 : 34, full: index == 0)
                        .padding(.vertical, 18)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("today.word.\(index)")
        }
        if !kasse.isPro {
            Button {
                helm.proDoor = .feature
            } label: {
                Text(Lingo.t("today.more.words"))
                    .font(Letter.serifItalic(15))
                    .foregroundStyle(ChartHue.deep)
            }
            .accessibilityIdentifier("today.more")
            .padding(.bottom, 8)
        }
    }

    private func ledger(_ world: WordWorld) -> some View {
        let deck = logbook.boxes(in: world)
        let due = logbook.dueCount(in: world)
        return VStack(alignment: .leading, spacing: 0) {
            Hairline(color: ChartHue.ink)
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "+" + Lingo.count(deck.seatedCount))
                        .font(Letter.sounding(30, weight: .semibold))
                        .foregroundStyle(ChartHue.deep)
                        .accessibilityIdentifier("today.seated")
                    Text(Lingo.t("today.seated"))
                        .font(Letter.serif(14))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(verbatim: Lingo.count(due))
                        .font(Letter.sounding(30, weight: .semibold))
                    Text(Lingo.t("today.due"))
                        .font(Letter.serif(14))
                }
            }
            .padding(.vertical, 16)
            Hairline()
            NavigationLink {
                EveningRoundScreen()
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(Lingo.t("today.evening"))
                            .font(Letter.serifStrong(20))
                        Text(logbook.eveningDone(in: world) ? Lingo.t("today.evening.done")
                             : eveningLine(logbook.eveningIDs(in: world, pro: kasse.isPro).count))
                            .font(Letter.serif(14))
                            .foregroundStyle(ChartHue.faint)
                    }
                    Spacer()
                    Image(systemName: "arrow.right").foregroundStyle(ChartHue.pencil)
                }
                .padding(.vertical, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("today.evening")
            Hairline()
            NavigationLink {
                WidgetGalleryScreen()
            } label: {
                HStack {
                    Text(Lingo.t("today.widgets"))
                        .font(Letter.serif(17))
                    Spacer()
                    Image(systemName: "rectangle.on.rectangle").foregroundStyle(ChartHue.deep)
                }
                .padding(.vertical, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("today.widgets")
            Hairline()
        }
        .padding(.top, 10)
    }

    private func eveningLine(_ count: Int) -> String {
        switch count {
        case 0: return Lingo.t("evening.none")
        case 1: return Lingo.t("today.evening.one")
        default: return Lingo.f("today.evening.count", count)
        }
    }

    private var noSoundingYet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Hairline(color: ChartHue.ink)
            Text(Lingo.t("today.nosounding.title"))
                .font(Letter.serifStrong(24))
                .padding(.top, 8)
            Text(Lingo.t("today.nosounding.body"))
                .font(Letter.serif(17))
                .fixedSize(horizontal: false, vertical: true)
            Button(Lingo.t("today.nosounding.go")) {
                if let world = logbook.world { helm.startSounding(world) }
            }
            .buttonStyle(StampButton())
            .accessibilityIdentifier("today.sound")
        }
    }
}
