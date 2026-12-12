import SwiftUI
import Charts
import LotCore

/// Reiter „Lotung“: letzte Lotung als Ergebnis, neue Lotung, Präzisionslotung (Pro), Verlauf.
struct ChartRoomScreen: View {
    @EnvironmentObject private var logbook: Logbook
    @EnvironmentObject private var kasse: Kasse
    @EnvironmentObject private var helm: Helm

    var body: some View {
        ChartPage {
            if let world = logbook.world, let record = logbook.readings(in: world).last {
                VStack(spacing: 0) {
                    SoundingResultScreen(record: record, freshFromSounding: false)
                    soundBar(world)
                }
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    Text(Lingo.t("room.empty"))
                        .font(Letter.serif(18))
                        .fixedSize(horizontal: false, vertical: true)
                    if let world = logbook.world {
                        Button(Lingo.t("room.sound")) { helm.startSounding(world) }
                            .buttonStyle(StampButton())
                            .accessibilityIdentifier("chart.sound")
                    }
                }
                .padding(24)
            }
        }
        .navigationTitle(Lingo.t("tab.chart"))
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    GrowthScreen()
                } label: {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                }
                .accessibilityLabel(Lingo.t("growth.title"))
                .accessibilityIdentifier("chart.growth")
            }
        }
    }

    private func soundBar(_ world: WordWorld) -> some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 10) {
                Button(Lingo.t("room.sound")) { helm.startSounding(world) }
                    .buttonStyle(StampButton(filled: false))
                    .accessibilityIdentifier("chart.sound")
                Button(Lingo.t(kasse.isPro ? "room.precise" : "room.precise.pro")) {
                    if kasse.isPro { helm.startSounding(world, precise: true) } else { helm.proDoor = .feature }
                }
                .buttonStyle(StampButton(filled: false, tint: ChartHue.pencil))
                .accessibilityIdentifier("chart.precise")
            }
            .font(Letter.serifStrong(16))
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .frame(maxWidth: 640)
        }
        .background(ChartHue.water)
    }
}

/// Wachstum: Startlotung, gelernte Wörter, Verlauf (Pro: Kurve über die Monate).
struct GrowthScreen: View {
    @EnvironmentObject private var logbook: Logbook
    @EnvironmentObject private var kasse: Kasse
    @EnvironmentObject private var helm: Helm

    var body: some View {
        ChartPage {
            PageScroll {
                ReadingColumn {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Lingo.t("growth.title"))
                            .font(Letter.display(34))
                            .padding(.top, 12)
                        if let world = logbook.world {
                            figures(world)
                            curve(world)
                            history(world)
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

    private func figures(_ world: WordWorld) -> some View {
        let valid = logbook.readings(in: world).filter { $0.reading.trust != .void }
        let first = valid.first.map { Lingo.span($0.reading.shownLow, $0.reading.shownHigh) } ?? "—"
        let last = valid.last.map { Lingo.span($0.reading.shownLow, $0.reading.shownHigh) } ?? "—"
        return VStack(spacing: 0) {
            Hairline(color: ChartHue.ink).padding(.top, 16)
            figureRow(Lingo.t("growth.start"), first)
            figureRow(Lingo.t("growth.latest"), last)
            figureRow(Lingo.t("growth.learned"), "+" + Lingo.count(logbook.boxes(in: world).seatedCount))
            Text(Lingo.t("growth.note"))
                .font(Letter.serif(13))
                .foregroundStyle(ChartHue.faint)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 10)
        }
    }

    private func figureRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(Letter.serif(16))
            Spacer()
            Text(verbatim: value).font(Letter.sounding(18, weight: .semibold))
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Hairline() }
    }

    @ViewBuilder
    private func curve(_ world: WordWorld) -> some View {
        let valid = logbook.readings(in: world).filter { $0.reading.trust != .void }
        if kasse.isPro {
            Chart(valid) { record in
                AreaMark(x: .value("day", LotDay.date(of: record.day)),
                         yStart: .value("low", record.reading.low), yEnd: .value("high", record.reading.high))
                    .foregroundStyle(ChartHue.deep.opacity(0.15))
                LineMark(x: .value("day", LotDay.date(of: record.day)), y: .value("words", record.reading.estimate))
                    .foregroundStyle(ChartHue.deep)
                PointMark(x: .value("day", LotDay.date(of: record.day)), y: .value("words", record.reading.estimate))
                    .foregroundStyle(ChartHue.pencil)
            }
            .frame(height: 220)
            .padding(.top, 22)
        } else {
            Button {
                helm.proDoor = .feature
            } label: {
                Text(Lingo.t("growth.pro"))
                    .font(Letter.serifItalic(15))
                    .foregroundStyle(ChartHue.deep)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 18)
            .accessibilityIdentifier("growth.pro")
        }
    }

    private func history(_ world: WordWorld) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            LegendCaption(text: Lingo.t("growth.list"))
                .padding(.top, 26)
                .padding(.bottom, 6)
            ForEach(logbook.readings(in: world).reversed()) { record in
                HStack(alignment: .firstTextBaseline) {
                    Text(LotDay.date(of: record.day).formatted(date: .abbreviated, time: .omitted))
                        .font(Letter.serif(15))
                    if record.precise {
                        Text(Lingo.t("growth.precise")).font(Letter.caps(9)).foregroundStyle(ChartHue.pencil)
                    }
                    Spacer()
                    Text(verbatim: record.reading.trust == .void ? "—" : Lingo.span(record.reading.shownLow, record.reading.shownHigh))
                        .font(Letter.sounding(15))
                }
                .padding(.vertical, 10)
                .overlay(alignment: .bottom) { Hairline() }
            }
        }
    }
}
