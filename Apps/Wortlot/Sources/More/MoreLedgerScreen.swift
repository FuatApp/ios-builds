import SwiftUI
import LotCore

/// „Mehr“: Welt, Tageswörter, Erinnerung, neue Lotung, Quellen, Rechtliches, Käufe wiederherstellen, Support.
struct MoreLedgerScreen: View {
    @EnvironmentObject private var logbook: Logbook
    @EnvironmentObject private var kasse: Kasse
    @EnvironmentObject private var helm: Helm
    @State private var bellExplained = false
    @State private var bellDenied = false
    @State private var restoreNote: String?

    var body: some View {
        ChartPage {
            ScrollView {
                ReadingColumn(width: 640) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Lingo.t("more.title"))
                            .font(Letter.display(40))
                            .padding(.top, 18)
                        proBlock
                        group(Lingo.t("more.group.learn")) {
                            worldRow
                            perDayRow
                            bellRow
                        }
                        group(Lingo.t("more.group.sounding")) {
                            actionRow(Lingo.t("more.sound"), id: "more.sound") {
                                if let world = logbook.world { helm.startSounding(world) }
                            }
                            actionRow(Lingo.t("more.precise"), id: "more.precise", locked: !kasse.isPro) {
                                if !kasse.isPro { helm.proDoor = .feature } else if let world = logbook.world {
                                    helm.startSounding(world, precise: true)
                                }
                            }
                            linkRow(Lingo.t("more.growth"), id: "more.growth") { GrowthScreen() }
                            linkRow(Lingo.t("more.bookmarks"), id: "more.bookmarks") { BookmarkScreen() }
                            linkRow(Lingo.t("more.widgets"), id: "more.widgets") { WidgetGalleryScreen() }
                        }
                        group(Lingo.t("more.group.about")) {
                            linkRow(Lingo.t("more.sources"), id: "more.sources") { SourcesScreen() }
                            if let privacy = ShoreLinks.privacy {
                                outRow(Lingo.t("more.privacy"), url: privacy, id: "more.privacy")
                            }
                            if let eula = ShoreLinks.eula {
                                outRow(Lingo.t("more.terms"), url: eula, id: "more.terms")
                            }
                            actionRow(Lingo.t("more.restore"), id: "more.restore") {
                                Task {
                                    await kasse.reclaim()
                                    restoreNote = Lingo.t(kasse.isPro ? "more.restore.ok" : "more.restore.none")
                                }
                            }
                            if let restoreNote {
                                Text(restoreNote).font(Letter.serifItalic(14)).foregroundStyle(ChartHue.pencil).padding(.vertical, 6)
                            }
                            if let support = ShoreLinks.support {
                                outRow(Lingo.t("more.support"), url: support, id: "more.support")
                            }
                        }
                        Text(versionLine)
                            .font(Letter.sounding(11))
                            .foregroundStyle(ChartHue.faint)
                            .padding(.top, 26)
                            .padding(.bottom, 30)
                    }
                    .padding(.horizontal, 24)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .alert(Lingo.t("bell.explain.title"), isPresented: $bellExplained) {
            Button(Lingo.t("bell.explain.allow")) { armBell(minute: logbook.state.reminderMinute) }
            Button(Lingo.t("common.cancel"), role: .cancel) {}
        } message: {
            Text(Lingo.t("bell.explain.body"))
        }
        .alert(Lingo.t("bell.denied.title"), isPresented: $bellDenied) {
            Button(Lingo.t("common.ok"), role: .cancel) {}
        } message: {
            Text(Lingo.t("bell.denied.body"))
        }
    }

    private var versionLine: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        return "Wortlot " + version
    }

    // MARK: Pro

    private var proBlock: some View {
        Button {
            if !kasse.isPro { helm.proDoor = .feature }
        } label: {
            HStack(alignment: .center, spacing: 14) {
                PlumbGlyph().frame(width: 12, height: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(Lingo.t(kasse.isPro ? "more.pro.active" : "more.pro.title"))
                        .font(Letter.serifStrong(20))
                    Text(Lingo.t(kasse.isPro ? "more.pro.thanks" : "more.pro.line"))
                        .font(Letter.serif(14))
                        .foregroundStyle(ChartHue.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if !kasse.isPro { Image(systemName: "arrow.right").foregroundStyle(ChartHue.pencil) }
            }
            .padding(16)
            .overlay(Rectangle().stroke(ChartHue.deep, lineWidth: 1.2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("more.lotpro")
        .padding(.top, 18)
    }

    // MARK: Lernen

    private var worldRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Lingo.t("more.world")).font(Letter.serif(17))
            HStack(spacing: 8) {
                ForEach(WordWorld.allCases) { world in
                    Button {
                        switchWorld(world)
                    } label: {
                        Text(Lingo.t(world == .de ? "world.de.name" : "world.en.name"))
                            .font(Letter.serifStrong(15))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .foregroundStyle(logbook.world == world ? ChartHue.water : ChartHue.deep)
                            .background(logbook.world == world ? ChartHue.deep : Color.clear)
                            .overlay(Rectangle().stroke(ChartHue.deep, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("more.world." + world.rawValue)
                }
                if !kasse.isPro {
                    Text(Lingo.t("more.world.pro")).font(Letter.serif(12)).foregroundStyle(ChartHue.faint)
                }
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private func switchWorld(_ world: WordWorld) {
        guard world != logbook.world else { return }
        guard kasse.isPro else {
            helm.proDoor = .feature
            return
        }
        logbook.choose(world)
        logbook.refreshPlan(pro: kasse.isPro)
        if logbook.edge(in: world) == nil { helm.startSounding(world) }
    }

    private var perDayRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Lingo.t("more.perday")).font(Letter.serif(17))
            HStack(spacing: 8) {
                ForEach([1] + Logbook.perDayChoices, id: \.self) { count in
                    let active = logbook.perDay(pro: kasse.isPro) == count
                    Button {
                        if count == 1 { return }
                        if kasse.isPro { logbook.setProPerDay(count, pro: true) } else { helm.proDoor = .feature }
                    } label: {
                        Text(verbatim: "\(count)")
                            .font(Letter.sounding(15, weight: .semibold))
                            .frame(width: 44, height: 34)
                            .foregroundStyle(active ? ChartHue.water : ChartHue.deep)
                            .background(active ? ChartHue.deep : Color.clear)
                            .overlay(Rectangle().stroke(ChartHue.deep, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("more.perday.\(count)")
                }
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private var bellRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(get: { logbook.state.reminderOn }, set: { wanted in
                if wanted {
                    bellExplained = true
                } else {
                    logbook.setReminder(on: false, minute: logbook.state.reminderMinute)
                    TideBell.disarm()
                }
            })) {
                Text(Lingo.t("more.bell")).font(Letter.serif(17))
            }
            .tint(ChartHue.deep)
            .accessibilityIdentifier("more.bell")
            if logbook.state.reminderOn {
                DatePicker(Lingo.t("more.bell.time"), selection: Binding(get: { bellDate }, set: { picked in
                    let parts = Calendar.current.dateComponents([.hour, .minute], from: picked)
                    armBell(minute: (parts.hour ?? 19) * 60 + (parts.minute ?? 0))
                }), displayedComponents: .hourAndMinute)
                .font(Letter.serif(16))
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private var bellDate: Date {
        let minute = logbook.state.reminderMinute
        return Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
    }

    private func armBell(minute: Int) {
        Task {
            let allowed = await TideBell.arm(minute: minute)
            logbook.setReminder(on: allowed, minute: minute)
            if !allowed { bellDenied = true }
        }
    }

    // MARK: Zeilen

    private func group<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            LegendCaption(text: title)
                .padding(.top, 30)
                .padding(.bottom, 6)
            Hairline(color: ChartHue.ink)
            rows()
        }
    }

    private func actionRow(_ title: String, id: String, locked: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            rowLabel(title, symbol: locked ? "lock" : "arrow.right")
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func linkRow<Target: View>(_ title: String, id: String, @ViewBuilder target: @escaping () -> Target) -> some View {
        NavigationLink {
            target()
        } label: {
            rowLabel(title, symbol: "chevron.right")
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func outRow(_ title: String, url: URL, id: String) -> some View {
        Link(destination: url) {
            rowLabel(title, symbol: "arrow.up.right")
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func rowLabel(_ title: String, symbol: String) -> some View {
        HStack {
            Text(title).font(Letter.serif(17))
            Spacer()
            Image(systemName: symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(ChartHue.deep)
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { Hairline() }
        .contentShape(Rectangle())
    }
}
