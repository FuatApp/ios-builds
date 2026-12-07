import SwiftUI
import SwiftData
import GebaerdeCore

/// Fortschritt: Sicherheit je Buchstabe, nächste Wiederholung, Verwechslungspaare.
struct JournalView: View {
    let onPractice: (PracticeRequest) -> Void
    @EnvironmentObject private var model: FingraModel
    @EnvironmentObject private var store: FingraPurchases
    @Environment(\.dismiss) private var dismiss
    @Query private var records: [LetterRecord]

    private var byKey: [String: LetterRecord] {
        Dictionary(records.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    summary
                    if let course = model.course {
                        grid(course)
                        confusions(course)
                    }
                }
                .padding(20)
            }
            .background(PetrolPaper.paper.ignoresSafeArea())
            .navigationTitle(Text("journal.title"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("ui.done") { dismiss() }
                        .accessibilityIdentifier("journal.close")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("journal.root")
    }

    private var own: [LetterRecord] { records.filter { $0.alphabet == model.alphabet.rawValue } }

    private var summary: some View {
        let mastered = own.filter { $0.level >= 4 }.count
        let practiced = own.filter { $0.successes > 0 }.count
        return HStack(spacing: 12) {
            stat(value: practiced, label: "journal.practiced")
            stat(value: mastered, label: "journal.mastered")
            stat(value: own.reduce(0) { $0 + $1.successes }, label: "journal.hits")
        }
    }

    private func stat(value: Int, label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: "\(value)")
                .font(Letterface.display(.title))
                .foregroundStyle(PetrolPaper.petrol)
            Text(label)
                .font(.caption)
                .foregroundStyle(PetrolPaper.graphiteSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .paperCard(fill: PetrolPaper.paperDeep)
        .accessibilityElement(children: .combine)
    }

    private func grid(_ course: Course) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("journal.letters")
                .font(Letterface.display(.title3))
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 12)], spacing: 14) {
                ForEach(course.letters(model.alphabet), id: \.id) { letter in
                    let r = byKey[LetterRecord.key(letter.alphabet, letter.glyph)]
                    VStack(spacing: 6) {
                        LetterStone(glyph: letter.glyph, strength: r?.strength ?? 0,
                                    locked: !course.isOpen(letter, pro: store.isPro))
                        Text(dueText(r))
                            .font(.caption2)
                            .foregroundStyle(PetrolPaper.graphiteSoft)
                            .multilineTextAlignment(.center)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: letter.glyph))
                    .accessibilityValue(Text(a11yValue(r)))
                }
            }
        }
    }

    /// Eigene Funktion statt Verkettung im ForEach-Builder (Typecheck-Zeit).
    private func a11yValue(_ r: LetterRecord?) -> String {
        let level: Int = r?.level ?? 0
        let strength: String = String(format: String(localized: "a11y.strength"), level, Recall.maxLevel)
        return strength + ", " + dueText(r)
    }

    private func dueText(_ r: LetterRecord?) -> String {
        guard let r, r.successes + r.misses > 0 else { return String(localized: "journal.new") }
        if r.dueAt <= Date() { return String(localized: "journal.dueNow") }
        return r.dueAt.formatted(.relative(presentation: .named))
    }

    @ViewBuilder
    private func confusions(_ course: Course) -> some View {
        let pairs = own.filter { !$0.confusedWith.isEmpty }
        if !pairs.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("journal.confusions")
                    .font(Letterface.display(.title3))
                    .accessibilityAddTraits(.isHeader)
                ForEach(pairs, id: \.key) { r in
                    Text(verbatim: "\(r.glyph) ↔ \(r.confusedWith)")
                        .font(.body.monospaced())
                }
                Button {
                    var queue: [LetterTemplate] = []
                    for r in pairs {
                        for g in [r.glyph, r.confusedWith, r.glyph] {
                            if let l = course.letter(g, in: model.alphabet), course.isOpen(l, pro: store.isPro) {
                                queue.append(l)
                            }
                        }
                    }
                    if !queue.isEmpty {
                        onPractice(PracticeRequest(letters: queue, title: String(localized: "journal.confusions")))
                    }
                } label: { Text("journal.confusions.practice") }
                    .buttonStyle(InkPressStyle())
                    .accessibilityIdentifier("journal.confusions.practice")
            }
            .paperCard()
        }
    }
}
