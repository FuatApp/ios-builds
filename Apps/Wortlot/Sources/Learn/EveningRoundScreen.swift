import SwiftUI
import LotCore

/// Abendrunde: Bedeutung → Wort, vier Antworten. Gratis 3 Fragen, Pro alle fälligen. Keine Werbung.
struct EveningRoundScreen: View {
    @EnvironmentObject private var logbook: Logbook
    @EnvironmentObject private var kasse: Kasse
    @State private var questions: [GlossQuestion] = []
    @State private var position = 0
    @State private var picked: Int?
    @State private var right = 0
    @State private var prepared = false

    var body: some View {
        ChartPage {
            PageScroll {
                ReadingColumn(width: 560) {
                    VStack(alignment: .leading, spacing: 0) {
                        if !prepared {
                            EmptyView()
                        } else if questions.isEmpty {
                            Text(Lingo.t("evening.none"))
                                .font(Letter.serif(17))
                                .padding(.top, 30)
                        } else if position < questions.count {
                            ask(questions[position])
                        } else {
                            summary
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 30)
                }
            }
        }
        .navigationTitle(Lingo.t("evening.title"))
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: prepare)
    }

    private func prepare() {
        guard !prepared, let world = logbook.world else { return }
        prepared = true
        let deck = logbook.boxes(in: world)
        let due = deck.due(on: logbook.today).map(\.id)
        var ids = kasse.isPro ? due : Array(due.prefix(3))
        if ids.count < 3 {
            let recent = deck.cards.values.sorted { ($0.addedDay, $0.id) > ($1.addedDay, $1.id) }.map(\.id)
            for id in logbook.todayIDs(in: world) + recent where ids.count < 3 && !ids.contains(id) {
                ids.append(id)
            }
        }
        let targets = ids.compactMap { logbook.shelf.entry($0, in: world) }
        let seed = Plumb64.blend(UInt64(logbook.today), logbook.state.salt)
        questions = GlossQuiz.evening(targets, pool: logbook.shelf.gloss(world), seed: seed)
    }

    private func ask(_ question: GlossQuestion) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Lingo.f("evening.progress", position + 1, questions.count))
                .font(Letter.sounding(12))
                .foregroundStyle(ChartHue.faint)
                .padding(.top, 18)
            Text(question.prompt)
                .font(Letter.serif(22))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 18)
                .accessibilityIdentifier("dusk.prompt")
            Hairline(color: ChartHue.ink)
            ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                Button {
                    choose(index, in: question)
                } label: {
                    HStack {
                        Text(option)
                            .font(Letter.serifStrong(21))
                            .strikethrough(picked != nil && picked == index && index != question.answerIndex, color: ChartHue.pencil)
                        Spacer()
                        if picked != nil && index == question.answerIndex {
                            Image(systemName: "checkmark").foregroundStyle(ChartHue.deep)
                        }
                    }
                    .padding(.vertical, 15)
                    .foregroundStyle(tint(index, question))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(picked != nil)
                .accessibilityIdentifier("dusk.option.\(index)")
                Hairline()
            }
            if picked != nil {
                Button(Lingo.t(position + 1 < questions.count ? "evening.next" : "evening.finish")) {
                    picked = nil
                    position += 1
                    if position >= questions.count { logbook.finishEvening() }
                }
                .buttonStyle(StampButton())
                .accessibilityIdentifier("dusk.next")
                .padding(.top, 22)
            }
        }
    }

    private func tint(_ index: Int, _ question: GlossQuestion) -> Color {
        guard let picked else { return ChartHue.ink }
        if index == question.answerIndex { return ChartHue.deep }
        return index == picked ? ChartHue.pencil : ChartHue.faint
    }

    private func choose(_ index: Int, in question: GlossQuestion) {
        guard picked == nil else { return }
        picked = index
        let correct = index == question.answerIndex
        if correct { right += 1 }
        logbook.grade(question.entryID, correct: correct)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            LegendCaption(text: Lingo.t("evening.done.caption"))
                .padding(.top, 24)
            Text(verbatim: "\(right) / \(questions.count)")
                .font(Letter.display(60))
                .accessibilityIdentifier("dusk.score")
            Text(Lingo.t("evening.done.body"))
                .font(Letter.serif(17))
                .fixedSize(horizontal: false, vertical: true)
            if let world = logbook.world {
                Text(Lingo.f("evening.seated", logbook.boxes(in: world).seatedCount))
                    .font(Letter.sounding(14))
                    .foregroundStyle(ChartHue.deep)
            }
        }
    }
}
