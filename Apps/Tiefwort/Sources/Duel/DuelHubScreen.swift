import SwiftUI
import LotCore

/// Was im Duell gerade ansteht.
struct DuelSession: Identifiable, Hashable {
    enum Turn: Hashable {
        /// Ich fordere heraus: spielen, dann Code verschicken.
        case challenge
        /// Ich nehme eine Herausforderung an (Punkte/Zeit des Herausforderers bekannt).
        case accept(theirScore: Int, theirSeconds: Int)
        /// Antwort-Code meines Freundes: nur Ergebnis zeigen.
        case verdict(theirScore: Int, theirSeconds: Int)
    }

    let id = UUID()
    let world: WordWorld
    let seed: UInt32
    let kind: Turn
}

/// Reiter „Duell“: herausfordern, Code einfügen, frühere Duelle. Gratis und unbegrenzt, ohne Werbung.
struct DuelHubScreen: View {
    @EnvironmentObject private var logbook: Logbook
    @EnvironmentObject private var helm: Helm
    @State private var typed = ""
    @State private var session: DuelSession?
    @State private var problem: String?

    var body: some View {
        ChartPage {
            PageScroll {
                ReadingColumn(width: 600) {
                    VStack(alignment: .leading, spacing: 0) {
                        LegendCaption(text: Lingo.t("duel.caption"))
                            .padding(.top, 18)
                        Text(Lingo.t("duel.title"))
                            .font(Letter.display(40))
                        Text(Lingo.t("duel.lead"))
                            .font(Letter.serif(17))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 6)
                        Button(Lingo.t("duel.challenge")) { challenge() }
                            .buttonStyle(StampButton())
                            .accessibilityIdentifier("duel.challenge")
                            .padding(.top, 22)
                        codeEntry
                        pastDuels
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 30)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $session) { current in
            DuelPlayScreen(session: current).id(current.id)
        }
        .onAppear(perform: takeIncoming)
        .onChange(of: helm.incomingDuel) { _, _ in takeIncoming() }
        .onChange(of: helm.challengeRequested) { _, wanted in
            if wanted { takeIncoming() }
        }
    }

    private var codeEntry: some View {
        VStack(alignment: .leading, spacing: 10) {
            Hairline(color: ChartHue.ink)
            LegendCaption(text: Lingo.t("duel.code.caption"))
            HStack(spacing: 10) {
                TextField(Lingo.t("duel.code.placeholder"), text: $typed)
                    .font(Letter.sounding(18))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit(join)
                    .padding(.vertical, 10)
                    .overlay(alignment: .bottom) { Hairline(color: ChartHue.ink) }
                    .accessibilityIdentifier("duel.field")
                PasteButton(payloadType: String.self) { strings in
                    if let first = strings.first {
                        typed = first
                        join()
                    }
                }
                .labelStyle(.iconOnly)
                .tint(ChartHue.deep)
            }
            Button(Lingo.t("duel.join")) { join() }
                .buttonStyle(StampButton(filled: false))
                .accessibilityIdentifier("duel.join")
            if let problem {
                Text(problem)
                    .font(Letter.serifItalic(15))
                    .foregroundStyle(ChartHue.pencil)
                    .accessibilityIdentifier("duel.problem")
            }
        }
        .padding(.top, 34)
    }

    private var pastDuels: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !logbook.state.duels.isEmpty {
                LegendCaption(text: Lingo.t("duel.history"))
                    .padding(.top, 34)
                    .padding(.bottom, 6)
                ForEach(logbook.state.duels.reversed()) { duel in
                    HStack(alignment: .firstTextBaseline) {
                        Text(LotDay.date(of: duel.day).formatted(date: .abbreviated, time: .omitted))
                            .font(Letter.serif(15))
                        Text(verbatim: duel.world == .de ? "DE" : "EN")
                            .font(Letter.caps(9))
                            .foregroundStyle(ChartHue.faint)
                        Spacer()
                        Text(verbatim: score(duel.myScore) + " : " + score(duel.theirScore))
                            .font(Letter.sounding(17, weight: .semibold))
                    }
                    .padding(.vertical, 11)
                    .overlay(alignment: .bottom) { Hairline() }
                }
            }
        }
    }

    private func score(_ value: Int?) -> String { value.map(String.init) ?? "–" }

    private func challenge() {
        problem = nil
        let world = logbook.world ?? .de
        let seed = LotSwitches.uiTest ? UInt32(0x0B5E_55ED) : UInt32.random(in: 1...UInt32.max)
        session = DuelSession(world: world, seed: seed, kind: .challenge)
    }

    private func join() {
        guard let ticket = DuelTicket.find(in: typed) else {
            problem = Lingo.t("duel.code.bad")
            return
        }
        open(ticket)
    }

    private func open(_ ticket: DuelTicket) {
        problem = nil
        switch ticket.role {
        case .challenge:
            session = DuelSession(world: ticket.world, seed: ticket.seed,
                                  kind: .accept(theirScore: ticket.score, theirSeconds: ticket.seconds))
        case .reply:
            guard let known = logbook.duel(seed: ticket.seed, world: ticket.world) else {
                problem = Lingo.t("duel.code.unknown")
                return
            }
            // Eine Antwort gehört zu einer eigenen Herausforderung; die eigene Antwort an andere zählt hier nicht.
            guard known.startedByMe else {
                problem = Lingo.t("duel.code.mine")
                return
            }
            logbook.storeTheirs(seed: ticket.seed, world: ticket.world, score: ticket.score, seconds: ticket.seconds)
            session = DuelSession(world: ticket.world, seed: ticket.seed,
                                  kind: .verdict(theirScore: ticket.score, theirSeconds: ticket.seconds))
        }
    }

    private func takeIncoming() {
        if let code = helm.incomingDuel {
            helm.incomingDuel = nil
            typed = code
            if let ticket = DuelTicket.find(in: code) { open(ticket) } else { problem = Lingo.t("duel.code.bad") }
        } else if helm.challengeRequested {
            helm.challengeRequested = false
            challenge()
        }
    }
}
