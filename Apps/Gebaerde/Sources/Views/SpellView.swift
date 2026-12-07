import SwiftUI
import GebaerdeCore

/// Buchstabier-Training (aktiv): Wort oder eigener Name, Buchstabe für Buchstabe mit dem Coach.
struct SpellView: View {
    @EnvironmentObject private var model: FingraModel
    @EnvironmentObject private var store: FingraPurchases
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var practice: PracticeRequest?
    @State private var paywall = false
    @State private var nameProblem = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("spell.body")
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                    nameCard
                    Text("spell.words")
                        .font(Letterface.display(.title3))
                        .accessibilityAddTraits(.isHeader)
                    if let course = model.course {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 10)], spacing: 10) {
                            ForEach(Array(course.words(model.alphabet).enumerated()), id: \.offset) { i, word in
                                wordButton(word, index: i, course: course)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(PetrolPaper.paper.ignoresSafeArea())
            .navigationTitle(Text("trail.spell.title"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("ui.done") { dismiss() }
                        .accessibilityIdentifier("spell.close")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("spell.root")
        .fullScreenCover(item: $practice) { PracticeView(request: $0) }
        .sheet(isPresented: $paywall) { PassSheet() }
    }

    private var nameCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("spell.name.title").font(.headline)
            TextField(text: $name) { Text("spell.name.placeholder") }
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(PetrolPaper.paper))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(PetrolPaper.hairline))
                .accessibilityIdentifier("spell.name")
            if nameProblem {
                Text("spell.name.problem")
                    .font(.footnote)
                    .foregroundStyle(PetrolPaper.copper)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button { start(name) } label: { Text("spell.start") }
                .buttonStyle(InkPressStyle())
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityIdentifier("spell.name.start")
        }
        .paperCard(fill: PetrolPaper.paperDeep)
    }

    private func wordButton(_ word: String, index: Int, course: Course) -> some View {
        let open = store.isPro || course.isFreeWord(word, alphabet: model.alphabet)
        return Button { start(word) } label: {
            HStack {
                Text(verbatim: word).font(.headline.monospaced())
                Spacer(minLength: 4)
                if !open {
                    Image(systemName: "lock.fill").font(.caption).accessibilityHidden(true)
                }
            }
            .foregroundStyle(open ? PetrolPaper.graphite : PetrolPaper.graphiteSoft)
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 12).fill(open ? PetrolPaper.paper : PetrolPaper.paperDeep))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(PetrolPaper.hairline))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("spell.word.\(index)")
        .accessibilityValue(open ? Text(verbatim: "") : Text("a11y.locked"))
    }

    private func start(_ word: String) {
        guard let course = model.course else { return }
        guard let tokens = course.tokens(word, alphabet: model.alphabet) else {
            nameProblem = true
            return
        }
        nameProblem = false
        let open = store.isPro || tokens.allSatisfy { Course.freeGlyphs.contains($0) }
        guard open else {
            paywall = true
            return
        }
        let letters = tokens.compactMap { course.letter($0, in: model.alphabet) }
        practice = PracticeRequest(letters: letters, title: word, spelled: tokens)
    }
}
