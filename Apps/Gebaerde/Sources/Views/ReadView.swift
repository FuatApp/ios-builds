import SwiftUI
import GebaerdeCore

/// Lese-Training (rezeptiv): die Referenzhand buchstabiert ein Wort, man tippt, was man sah.
/// Stufe 1 ist frei; „Bewegung reduzieren“ verlangsamt das Tempo.
struct ReadView: View {
    @EnvironmentObject private var model: FingraModel
    @EnvironmentObject private var store: FingraPurchases
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = Course.readingStages[0]
    @State private var word: String?
    @State private var tokens: [String] = []
    @State private var shown: String?
    @State private var phase: Phase = .idle
    @State private var answer = ""
    @State private var correct = false
    @State private var paywall = false
    @State private var playback: Task<Void, Never>?
    @State private var round = 0

    enum Phase { case idle, playing, answering, result }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("read.body")
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                    stagePicker
                    stageArea
                }
                .padding(20)
            }
            .background(PetrolPaper.paper.ignoresSafeArea())
            .navigationTitle(Text("trail.read.title"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("ui.done") { dismiss() }
                        .accessibilityIdentifier("read.close")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("read.root")
        .sheet(isPresented: $paywall) { PassSheet() }
        .onDisappear { playback?.cancel() }
    }

    private var stagePicker: some View {
        HStack(spacing: 8) {
            ForEach(Course.readingStages) { s in
                let open = s.isFree || store.isPro
                Button {
                    if open {
                        stage = s
                        reset()
                    } else {
                        paywall = true
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(String(format: String(localized: "read.stage"), s.id))
                        if !open { Image(systemName: "lock.fill").font(.caption2).accessibilityHidden(true) }
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 40)
                    .foregroundStyle(stage == s ? PetrolPaper.paper : PetrolPaper.petrol)
                    .background(Capsule().fill(stage == s ? PetrolPaper.petrol : PetrolPaper.paper))
                    .overlay(Capsule().stroke(PetrolPaper.petrol.opacity(0.5)))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("read.stage.\(s.id)")
                .accessibilityAddTraits(stage == s ? .isSelected : [])
                .accessibilityValue(open ? Text(verbatim: "") : Text("a11y.locked"))
            }
        }
    }

    @ViewBuilder
    private var stageArea: some View {
        VStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 18).fill(PetrolPaper.paperDeep)
                if let g = shown {
                    ReferenceHandView(frames: model.poses.reference(model.alphabet, g), mirrored: model.mirrorReference)
                        .padding(12)
                        .id("\(round)-\(g)-\(tokens.count)")
                } else {
                    Image(systemName: "eye")
                        .font(.system(size: 44, weight: .thin))
                        .foregroundStyle(PetrolPaper.petrol.opacity(0.5))
                }
            }
            .frame(height: 300)
            .accessibilityElement()
            .accessibilityLabel(Text(phase == .playing ? LocalizedStringKey("read.a11y.playing")
                                                        : LocalizedStringKey("read.a11y.idle")))
            .accessibilityIdentifier("read.stage")

            switch phase {
            case .idle:
                Button { startRound() } label: { Text("read.start") }
                    .buttonStyle(InkPressStyle())
                    .accessibilityIdentifier("read.start")
            case .playing:
                Text("read.watch").font(.headline)
            case .answering:
                TextField(text: $answer) { Text("read.answer.placeholder") }
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(PetrolPaper.paper))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(PetrolPaper.hairline))
                    .accessibilityIdentifier("read.answer")
                    .onSubmit(check)
                HStack(spacing: 12) {
                    Button { play() } label: { Text("read.replay") }
                        .buttonStyle(InkPressStyle(prominent: false))
                    Button(action: check) { Text("read.check") }
                        .buttonStyle(InkPressStyle())
                        .accessibilityIdentifier("read.check")
                }
            case .result:
                VStack(alignment: .leading, spacing: 8) {
                    Label(correct ? LocalizedStringKey("read.result.right") : LocalizedStringKey("read.result.wrong"),
                          systemImage: correct ? "checkmark.circle" : "arrow.uturn.backward.circle")
                        .font(Letterface.display(.title3))
                        .accessibilityIdentifier("read.result")
                    Text(String(format: String(localized: "read.result.word"), word ?? ""))
                        .font(.body)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button { startRound() } label: { Text("read.nextWord") }
                    .buttonStyle(InkPressStyle())
                    .accessibilityIdentifier("read.next")
            }
        }
    }

    private func reset() {
        playback?.cancel()
        phase = .idle
        shown = nil
        word = nil
        answer = ""
    }

    private func startRound() {
        guard let course = model.course else { return }
        let pool = course.readingWords(model.alphabet, stage: stage)
        guard let w = pool.filter({ $0 != word }).randomElement() ?? pool.first,
              let t = course.tokens(w, alphabet: model.alphabet) else { return }
        word = w
        tokens = t
        answer = ""
        play()
    }

    private func play() {
        playback?.cancel()
        phase = .playing
        round += 1
        let perLetter = stage.secondsPerLetter + (reduceMotion ? 0.5 : 0)
        let letters = tokens
        playback = Task { @MainActor in
            for g in letters {
                // Kurze Leere zwischen gleichen Buchstaben, damit „OO“ als zwei Zeichen lesbar ist.
                shown = nil
                try? await Task.sleep(nanoseconds: 150_000_000)
                guard !Task.isCancelled else { return }
                shown = g
                try? await Task.sleep(nanoseconds: UInt64(perLetter * 1_000_000_000))
                guard !Task.isCancelled else { return }
            }
            shown = nil
            phase = .answering
        }
    }

    private func check() {
        guard let course = model.course, let w = word else { return }
        let typed = course.tokens(answer, alphabet: model.alphabet) ?? []
        correct = typed == tokens || answer.uppercased() == w
        phase = .result
        AccessibilityNotification.Announcement(correct ? String(localized: "read.result.right") : String(localized: "read.result.wrong")).post()
    }
}
