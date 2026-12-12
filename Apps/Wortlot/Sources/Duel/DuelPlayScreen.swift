import SwiftUI
import UIKit
import LotCore

/// Zehn Fragen, je 12 Sekunden, Wort → Bedeutung. Danach Ergebniskarte und Code.
struct DuelPlayScreen: View {
    @EnvironmentObject private var logbook: Logbook
    let session: DuelSession
    @State private var questions: [GlossQuestion] = []
    @State private var position = 0
    @State private var picked: Int?
    @State private var points = 0
    @State private var spent = 0.0
    @State private var left = Double(DuelDeck.secondsPerQuestion)
    @State private var finished = false
    @State private var loaded = false

    var body: some View {
        ChartPage {
            ScrollView {
                ReadingColumn(width: 600) {
                    VStack(alignment: .leading, spacing: 0) {
                        if case .verdict(let theirs, let theirTime) = session.kind {
                            verdict(theirs: theirs, theirTime: theirTime)
                        } else if finished {
                            outcome
                        } else if position < questions.count {
                            board(questions[position])
                        } else if loaded {
                            Text(Lingo.t("duel.nodata"))
                                .font(Letter.serif(17))
                                .padding(.top, 30)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 30)
                }
            }
        }
        .toolbar(.visible, for: .navigationBar)
        .navigationTitle(Lingo.t("duel.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: dealQuestions)
        .task(id: position * 100 + questions.count) { await tick() }
    }

    private func dealQuestions() {
        guard !loaded else { return }
        loaded = true
        if case .verdict = session.kind { return }
        questions = DuelDeck.questions(seed: session.seed, world: session.world, entries: logbook.shelf.gloss(session.world))
        _ = logbook.startDuel(seed: session.seed, world: session.world, startedByMe: session.kind == .challenge)
    }

    /// 12-s-Uhr je Frage; abgelaufen zählt als falsch.
    private func tick() async {
        guard !finished, position < questions.count else { return }
        left = Double(DuelDeck.secondsPerQuestion)
        let start = Date()
        while !Task.isCancelled && picked == nil {
            let used = Date().timeIntervalSince(start)
            left = max(0, Double(DuelDeck.secondsPerQuestion) - used)
            if left <= 0 {
                answer(nil)
                return
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    private func board(_ question: GlossQuestion) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(Lingo.f("duel.progress", position + 1, questions.count))
                Spacer()
                Text(verbatim: String(format: "%04.1f s", left))
                    .foregroundStyle(left < 4 ? ChartHue.pencil : ChartHue.faint)
                    .accessibilityIdentifier("duel.clock")
            }
            .font(Letter.sounding(13))
            .padding(.top, 18)
            GeometryReader { box in
                Rectangle().fill(ChartHue.pencil)
                    .frame(width: box.size.width * CGFloat(left / Double(DuelDeck.secondsPerQuestion)), height: 2)
            }
            .frame(height: 2)
            .padding(.top, 6)
            Text(question.prompt)
                .font(Letter.display(44))
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .padding(.vertical, 22)
                .accessibilityIdentifier("duel.word")
            Hairline(color: ChartHue.ink)
            ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                Button {
                    answer(index)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Text(verbatim: ["a", "b", "c", "d"][min(index, 3)])
                            .font(Letter.sounding(14, weight: .bold))
                            .foregroundStyle(ChartHue.pencil)
                        Text(option)
                            .font(Letter.serif(17))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if picked != nil && index == question.answerIndex {
                            Image(systemName: "checkmark").foregroundStyle(ChartHue.deep)
                        }
                    }
                    .padding(.vertical, 13)
                    .foregroundStyle(shade(index, question))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(picked != nil)
                .accessibilityIdentifier("duel.option.\(index)")
                Hairline()
            }
        }
    }

    private func shade(_ index: Int, _ question: GlossQuestion) -> Color {
        guard let picked else { return ChartHue.ink }
        if index == question.answerIndex { return ChartHue.deep }
        return index == picked ? ChartHue.pencil : ChartHue.faint
    }

    private func answer(_ index: Int?) {
        guard picked == nil, position < questions.count else { return }
        let question = questions[position]
        picked = index ?? -1
        spent += Double(DuelDeck.secondsPerQuestion) - left
        if index == question.answerIndex { points += 1 }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 650_000_000)
            picked = nil
            if position + 1 >= questions.count {
                settle()
            } else {
                position += 1
            }
        }
    }

    private func settle() {
        finished = true
        let seconds = Int(spent.rounded(.up))
        logbook.storeMine(seed: session.seed, world: session.world, score: points, seconds: seconds)
        if case .accept(let theirs, let theirTime) = session.kind {
            logbook.storeTheirs(seed: session.seed, world: session.world, score: theirs, seconds: theirTime)
        }
    }

    private var myTicket: DuelTicket {
        let seconds = Int(spent.rounded(.up))
        switch session.kind {
        case .challenge:
            return DuelTicket(role: .challenge, world: session.world, seed: session.seed, score: points, seconds: seconds)
        case .accept, .verdict:
            return DuelTicket(role: .reply, world: session.world, seed: session.seed, score: points, seconds: seconds)
        }
    }

    @ViewBuilder
    private var outcome: some View {
        switch session.kind {
        case .challenge:
            DuelVerdictCard(mine: points, theirs: nil, world: session.world)
                .padding(.top, 20)
            DuelCodePanel(ticket: myTicket, intro: Lingo.t("duel.send.challenge"))
        case .accept(let theirs, _):
            DuelVerdictCard(mine: points, theirs: theirs, world: session.world)
                .padding(.top, 20)
            DuelCodePanel(ticket: myTicket, intro: Lingo.t("duel.send.reply"))
        case .verdict:
            EmptyView()
        }
    }

    @ViewBuilder
    private func verdict(theirs: Int, theirTime: Int) -> some View {
        let mine = logbook.duel(seed: session.seed, world: session.world)?.myScore
        DuelVerdictCard(mine: mine ?? 0, theirs: theirs, world: session.world)
            .padding(.top, 20)
        if let mine, mine == theirs, let myTime = logbook.duel(seed: session.seed, world: session.world)?.mySeconds {
            Text(Lingo.f("duel.tiebreak", myTime, theirTime))
                .font(Letter.sounding(13))
                .foregroundStyle(ChartHue.faint)
                .padding(.top, 12)
        }
    }
}

/// Ergebniskarte „Duell 8 : 6“.
struct DuelVerdictCard: View {
    let mine: Int
    let theirs: Int?
    let world: WordWorld

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                LegendCaption(text: Lingo.t("duel.card.caption"), tint: ChartHue.ink)
                Spacer()
                Text(verbatim: world == .de ? "DE" : "EN").font(Letter.caps(10))
            }
            Text(verbatim: theirs.map { "\(mine) : \($0)" } ?? "\(mine) / \(DuelDeck.questionCount)")
                .font(Letter.display(78))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("duel.result")
            Text(line)
                .font(Letter.serifItalic(18))
                .foregroundStyle(ChartHue.pencil)
            HStack {
                Text(Lingo.t("duel.card.you")).font(Letter.sounding(11))
                Spacer()
                if theirs != nil { Text(Lingo.t("duel.card.friend")).font(Letter.sounding(11)) }
            }
            .foregroundStyle(ChartHue.faint)
        }
        .padding(20)
        .overlay(Rectangle().stroke(ChartHue.ink, lineWidth: 1))
    }

    private var line: String {
        guard let theirs else { return Lingo.t("duel.card.waiting") }
        if mine > theirs { return Lingo.t("duel.card.won") }
        if mine < theirs { return Lingo.t("duel.card.lost") }
        return Lingo.t("duel.card.tie")
    }
}

/// Code zum Verschicken: Link teilen, kopieren oder abtippen lassen.
struct DuelCodePanel: View {
    let ticket: DuelTicket
    let intro: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(intro)
                .font(Letter.serif(17))
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: ticket.code)
                .font(Letter.sounding(26, weight: .semibold))
                .textSelection(.enabled)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .accessibilityIdentifier("duel.code")
            if let link = ticket.shareURL {
                ShareLink(item: link, message: Text(Lingo.f("duel.share.message", ticket.code))) {
                    Text(Lingo.t("duel.share"))
                }
                .buttonStyle(StampButton())
                .accessibilityIdentifier("duel.share")
            }
            Button(copied ? Lingo.t("duel.copied") : Lingo.t("duel.copy")) {
                UIPasteboard.general.string = ticket.code
                copied = true
            }
            .buttonStyle(StampButton(filled: false))
            .accessibilityIdentifier("duel.copy")
        }
        .padding(.top, 24)
    }
}
