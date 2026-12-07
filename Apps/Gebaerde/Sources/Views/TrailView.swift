import SwiftUI
import SwiftData
import GebaerdeCore

/// Startseite: Lernpfad aus Stationen à drei Buchstaben, fällige Wiederholungen, Werkzeuge.
struct TrailView: View {
    @EnvironmentObject private var model: FingraModel
    @EnvironmentObject private var store: FingraPurchases
    @Query private var records: [LetterRecord]
    @State private var practice: PracticeRequest?
    @State private var paywall = false
    @State private var panel: Panel?

    enum Panel: String, Identifiable {
        case spell, read, calibrate, journal, settings
        var id: String { rawValue }
    }

    private var course: Course? { model.course }

    private var byKey: [String: LetterRecord] {
        Dictionary(records.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    dueCard
                    trail
                    tools
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .background(PetrolPaper.paper.ignoresSafeArea())
            // Einziger Werbeplatz der App (Gratisversion): fest unter dem Lernpfad, außerhalb des
            // Scrollinhalts. Abgebaut, solange eine Übung, ein Werkzeug, Paywall oder Einstellungen offen sind.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                PlacardShelf(suspended: practice != nil || paywall || panel != nil)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { panel = .journal } label: {
                        Image(systemName: "chart.bar.doc.horizontal")
                    }
                    .accessibilityLabel(Text("journal.title"))
                    .accessibilityIdentifier("trail.journal")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { panel = .settings } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel(Text("prefs.title"))
                    .accessibilityIdentifier("trail.settings")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trail.root")
        .fullScreenCover(item: $practice) { request in
            PracticeView(request: request)
        }
        .sheet(isPresented: $paywall) {
            PassSheet()
        }
        .sheet(item: $panel) { p in
            switch p {
            case .spell: SpellView()
            case .read: ReadView()
            case .calibrate: CalibrationView()
            case .journal: JournalView(onPractice: { request in
                panel = nil
                practice = request
            })
            case .settings: PrefsSheet()
            }
        }
    }

    // MARK: Teile

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                Text(verbatim: "Fingra")
                    .font(Letterface.display())
                    .foregroundStyle(PetrolPaper.petrol)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                AlphabetSwitch(selection: $model.alphabet)
            }
            Text(model.alphabet.longName)
                .font(.subheadline)
                .foregroundStyle(PetrolPaper.graphiteSoft)
        }
    }

    private var dueLetters: [LetterTemplate] {
        guard let course else { return [] }
        let now = Date()
        return course.letters(model.alphabet).filter { letter in
            guard course.isOpen(letter, pro: store.isPro),
                  let r = byKey[LetterRecord.key(letter.alphabet, letter.glyph)] else { return false }
            return r.successes + r.misses > 0 && r.dueAt <= now
        }
    }

    @ViewBuilder
    private var dueCard: some View {
        let due = dueLetters
        if !due.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("trail.due.title")
                    .font(Letterface.display(.title3))
                Text(due.map(\.glyph).joined(separator: " · "))
                    .font(.body.monospaced())
                    .foregroundStyle(PetrolPaper.graphiteSoft)
                Button {
                    practice = PracticeRequest(letters: due, title: String(localized: "trail.due.title"))
                } label: {
                    Text(String(format: String(localized: "trail.due.action"), due.count))
                }
                .buttonStyle(InkPressStyle())
                .accessibilityIdentifier("trail.due")
            }
            .paperCard(fill: PetrolPaper.paperDeep)
        }
    }

    @ViewBuilder
    private var trail: some View {
        if let course {
            let stations = course.stations(model.alphabet)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(stations.enumerated()), id: \.offset) { i, letters in
                    station(number: i + 1, letters: letters, course: course, last: i == stations.count - 1)
                }
            }
        }
    }

    private func station(number: Int, letters: [LetterTemplate], course: Course, last: Bool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                Text(verbatim: "\(number)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .frame(width: 26, height: 26)
                    .background(Circle().stroke(PetrolPaper.petrol, lineWidth: 1))
                    .foregroundStyle(PetrolPaper.petrol)
                if !last {
                    Rectangle()
                        .fill(PetrolPaper.petrol.opacity(0.25))
                        .frame(width: 1)
                        .frame(maxHeight: .infinity)
                }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Text(String(format: String(localized: "trail.station"), number))
                    .font(Letterface.caps)
                    .foregroundStyle(PetrolPaper.graphiteSoft)
                HStack(spacing: 14) {
                    ForEach(letters, id: \.id) { letter in
                        stone(letter, station: letters, course: course)
                    }
                }
            }
            .padding(.bottom, 22)
        }
    }

    private func stone(_ letter: LetterTemplate, station: [LetterTemplate], course: Course) -> some View {
        let open = course.isOpen(letter, pro: store.isPro)
        let record = byKey[LetterRecord.key(letter.alphabet, letter.glyph)]
        let strength = record?.strength ?? 0
        return Button {
            if open {
                let start = station.firstIndex { $0.glyph == letter.glyph } ?? 0
                let queue = Array(station[start...]).filter { course.isOpen($0, pro: store.isPro) }
                practice = PracticeRequest(letters: queue, title: String(localized: "practice.title"))
            } else {
                paywall = true
            }
        } label: {
            LetterStone(glyph: letter.glyph, strength: strength, locked: !open)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("trail.letter.\(letter.glyph)")
        .accessibilityLabel(Text(verbatim: letter.glyph))
        .accessibilityValue(Text(open
            ? String(format: String(localized: "a11y.strength"), record?.level ?? 0, Recall.maxLevel)
            : String(localized: "a11y.locked")))
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("trail.tools")
                .font(Letterface.display(.title3))
                .accessibilityAddTraits(.isHeader)
            toolRow("trail.spell.title", "trail.spell.body", icon: "character.cursor.ibeam", id: "trail.spell") { panel = .spell }
            toolRow("trail.read.title", "trail.read.body", icon: "eye", id: "trail.read") { panel = .read }
            toolRow("trail.calibrate.title", model.calibration == nil ? "trail.calibrate.body" : "trail.calibrate.done",
                    icon: "hand.raised", id: "trail.calibrate") { panel = .calibrate }
        }
    }

    private func toolRow(_ title: LocalizedStringKey, _ body: LocalizedStringKey, icon: String, id: String,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(PetrolPaper.petrol)
                    .frame(width: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(body).font(.subheadline).foregroundStyle(PetrolPaper.graphiteSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(PetrolPaper.graphiteSoft)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(PetrolPaper.graphite)
            .paperCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}
