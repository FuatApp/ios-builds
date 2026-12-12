import SwiftUI
import LotCore

/// Wurzel: Erststart (Welt wählen) oder die vier Reiter. Lotung als Vollbild, Pro-Seite und Wortkarte als Blatt.
struct HarborView: View {
    @EnvironmentObject private var logbook: Logbook
    @EnvironmentObject private var kasse: Kasse
    @EnvironmentObject private var inserat: Inserat
    @EnvironmentObject private var helm: Helm
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if logbook.world == nil {
                WorldPickScreen()
            } else {
                reiter
            }
        }
        .fullScreenCover(item: $helm.sounding) { launch in
            SoundingFlow(launch: launch)
                .environmentObject(logbook)
                .environmentObject(kasse)
                .environmentObject(helm)
        }
        .sheet(item: $helm.proDoor) { door in
            PaywallScreen(door: door)
                .environmentObject(logbook)
                .environmentObject(kasse)
                .modifier(RoomySheet())
        }
        .sheet(item: $helm.wordLink) { link in
            NavigationStack {
                WordCardScreen(entryID: link.id)
                    .environmentObject(logbook)
                    .environmentObject(kasse)
                    .environmentObject(inserat)
                    .environmentObject(helm)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(Lingo.t("common.close")) { helm.wordLink = nil }
                                .accessibilityIdentifier("word.sheet.close")
                        }
                    }
            }
        }
        .sheet(isPresented: $inserat.noticeShown) {
            InseratNotice()
                .environmentObject(logbook)
                .environmentObject(inserat)
                .environmentObject(kasse)
        }
        .tint(ChartHue.deep)
        .task {
            await kasse.open()
            logbook.refreshPlan(pro: kasse.isPro)
        }
        .onChange(of: logbook.state.soundings.count) { _, _ in
            logbook.refreshPlan(pro: kasse.isPro)
        }
        .onChange(of: kasse.isPro) { _, isPro in
            logbook.refreshPlan(pro: isPro)
        }
        .onChange(of: helm.incomingDuel) { _, code in
            // Duell-Link geöffnet: Werbehinweis weg, „Heute“ zeigt ihn später noch einmal.
            if code != nil { inserat.noticeShown = false }
        }
        .onChange(of: phase) { _, now in
            if now == .active { logbook.refreshPlan(pro: kasse.isPro) }
        }
    }

    private var reiter: some View {
        TabView(selection: $helm.tab) {
            NavigationStack { TodayScreen() }
                .tabItem { Label(Lingo.t("tab.today"), systemImage: "text.book.closed") }
                .tag(Helm.Berth.today)
            NavigationStack { ChartRoomScreen() }
                .tabItem { Label(Lingo.t("tab.chart"), systemImage: "water.waves") }
                .tag(Helm.Berth.chart)
            NavigationStack { DuelHubScreen() }
                .tabItem { Label(Lingo.t("tab.duel"), systemImage: "person.2") }
                .tag(Helm.Berth.duel)
            NavigationStack { MoreLedgerScreen() }
                .tabItem { Label(Lingo.t("tab.more"), systemImage: "ellipsis") }
                .tag(Helm.Berth.more)
        }
    }
}

/// Hintergrund und Grundfarben für jede Seite.
struct ChartPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .foregroundStyle(ChartHue.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(ChartHue.water.ignoresSafeArea())
    }
}

/// Lesespalte: auf dem iPad mittig und nicht breiter als eine Buchseite.
struct ReadingColumn<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var widthClass
    var width: CGFloat = 620
    @ViewBuilder var content: Content
    private var wide: Bool { widthClass == .regular }

    var body: some View {
        content
            .modifier(WideReading())
            .frame(maxWidth: wide ? width * 1.2 : width, alignment: .leading)
            .frame(maxWidth: .infinity)
    }
}

/// iPad: Buchschrift zwei Stufen größer, sonst wirkt die Seite leer. Größere Systemeinstellungen gelten weiter.
struct WideReading: ViewModifier {
    @Environment(\.horizontalSizeClass) private var widthClass

    func body(content: Content) -> some View {
        if widthClass == .regular {
            content.dynamicTypeSize(.xxLarge...)
        } else {
            content
        }
    }
}

/// Blatt in Seitengröße statt als kleines Fenster (iPad). Auf dem iPhone ohne Wirkung.
struct RoomySheet: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.presentationSizing(.page)
        } else {
            content
        }
    }
}

/// Seite, die kurzen Inhalt auf dem iPad senkrecht mittig setzt und längeren ganz normal scrollt.
struct PageScroll<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var widthClass
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { page in
            ScrollView {
                content.frame(minHeight: widthClass == .regular ? page.size.height * 0.94 : nil, alignment: .center)
            }
        }
    }
}

/// Knopf im Stil eines Stempels: gefüllt (Hauptaktion) oder gerahmt.
struct StampButton: ButtonStyle {
    var filled = true
    var tint: Color = ChartHue.deep

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Letter.serifStrong(18))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 12)
            .foregroundStyle(filled ? ChartHue.water : tint)
            .background(filled ? tint : Color.clear)
            .overlay(Rectangle().stroke(tint, lineWidth: filled ? 0 : 1.2))
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}
