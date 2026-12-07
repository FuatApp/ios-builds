import SwiftUI
import SwiftData
import GebaerdeCore

/// Hülle: baut die Übungsrunde, sobald Umgebung (Modell, Kontext) verfügbar ist.
struct PracticeView: View {
    let request: PracticeRequest
    @EnvironmentObject private var model: FingraModel
    @Environment(\.modelContext) private var context
    @State private var session: PracticeSession?

    var body: some View {
        ZStack {
            PetrolPaper.petrolNight.ignoresSafeArea()
            if let session {
                PracticeStage(session: session, title: request.title)
            }
        }
        .onAppear {
            guard session == nil, let coach = model.coach() else { return }
            let s = PracticeSession(queue: request.letters, spelled: request.spelled, coach: coach,
                                    feed: model.makeFeed(), context: context)
            session = s
            s.begin()
        }
        .onDisappear { session?.end() }
    }
}

struct PracticeStage: View {
    @ObservedObject var session: PracticeSession
    let title: String
    @EnvironmentObject private var model: FingraModel
    @EnvironmentObject private var store: FingraPurchases
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var glyphSize: CGFloat = 54
    @State private var showReference = false
    @State private var showPaywall = false
    @State private var burst = false

    var body: some View {
        ZStack {
            backdrop
            HandOverlay(hand: session.hand, score: session.ring, confirmed: session.phase == .confirmed,
                        burst: burst, reduceMotion: reduceMotion)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            VStack(spacing: 12) {
                topBar
                Spacer(minLength: 0)
                if session.phase == .finished {
                    summary
                } else if session.cameraUnavailable {
                    cameraMissing
                } else {
                    panel
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("practice.root")
        .sheet(isPresented: $showReference) {
            if let letter = session.current {
                ReferenceSheet(letter: letter)
            }
        }
        .sheet(isPresented: $showPaywall) {
            PassSheet()
        }
        .onAppear {
            session.onConfirmed = { _ in afterConfirm() }
        }
        .onChange(of: session.phase) { _, phase in
            if phase == .confirmed, !reduceMotion {
                burst = false
                withAnimation(.easeOut(duration: 0.7)) { burst = true }
            } else if phase != .confirmed {
                burst = false
            }
        }
    }

    /// Paywall genau einmal von selbst: nach dem dritten bestätigten Buchstaben, nie davor.
    private func afterConfirm() {
        guard !store.isPro, !model.paywallAfterSuccessShown else { return }
        if Ledger.confirmedCount(in: context) >= 3 {
            model.paywallAfterSuccessShown = true
            showPaywall = true
        }
    }

    // MARK: Hintergrund

    @ViewBuilder
    private var backdrop: some View {
        if let s = session.feed.previewSession {
            CameraPreview(session: s).ignoresSafeArea()
        } else {
            // Simulator/Tests: keine Kamera, ruhige Fläche statt Kamerabild.
            LinearGradient(colors: [PetrolPaper.petrolNight, PetrolPaper.petrol], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
    }

    // MARK: Kopfzeile

    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(PetrolPaper.paper))
                    .foregroundStyle(PetrolPaper.petrol)
            }
            .accessibilityLabel(Text("ui.close"))
            .accessibilityIdentifier("practice.close")
            Spacer()
            Text(verbatim: progressText)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule().fill(PetrolPaper.paper))
                .foregroundStyle(PetrolPaper.petrol)
                .accessibilityLabel(Text(String(format: String(localized: "a11y.progress"),
                                                min(session.index + 1, session.queue.count), session.queue.count)))
            Spacer()
            Button {
                showReference = true
            } label: {
                Image(systemName: "hand.point.up.braille")
                    .font(.headline)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(PetrolPaper.paper))
                    .foregroundStyle(PetrolPaper.petrol)
            }
            .accessibilityLabel(Text("practice.reference"))
            .accessibilityIdentifier("practice.reference")
            .disabled(session.current == nil)
        }
        .padding(.top, 8)
    }

    private var progressText: String {
        "\(min(session.index + 1, session.queue.count)) / \(session.queue.count)"
    }

    // MARK: Rückmeldung

    private var panel: some View {
        VStack(alignment: .leading, spacing: 14) {
            if session.isSpelling { spelledWord }
            HStack(alignment: .center, spacing: 16) {
                ZStack {
                    TraceRing(progress: session.phase == .holding ? max(session.ring, session.holdProgress) : session.ring,
                              lineWidth: 6)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: session.ring)
                    if session.phase == .confirmed {
                        Image(systemName: "checkmark")
                            .font(.system(size: glyphSize * 0.6, weight: .bold))
                            .foregroundStyle(PetrolPaper.petrol)
                            .accessibilityHidden(true)
                    } else {
                        Text(verbatim: session.current?.glyph ?? "")
                            .font(Letterface.glyph(size: glyphSize * ((session.current?.glyph.count ?? 1) > 1 ? 0.55 : 1)))
                            .foregroundStyle(PetrolPaper.graphite)
                    }
                }
                .frame(width: glyphSize * 1.7, height: glyphSize * 1.7)
                .accessibilityElement()
                .accessibilityLabel(Text(String(format: String(localized: "a11y.target"), session.current?.glyph ?? "")))

                VStack(alignment: .leading, spacing: 6) {
                    Text(statusKey)
                        .font(Letterface.display(.title3))
                        .foregroundStyle(PetrolPaper.graphite)
                        .accessibilityIdentifier(session.phase == .confirmed ? "practice.confirmed" : "practice.status")
                    if let hint = session.hint, session.phase != .confirmed {
                        Text(verbatim: hint)
                            .font(.body)
                            .foregroundStyle(PetrolPaper.graphite)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("practice.hint")
                    }
                    if let other = session.looksLike, session.phase == .adjusting {
                        Text(String(format: String(localized: "practice.looksLike"), other))
                            .font(.callout)
                            .foregroundStyle(PetrolPaper.copper)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if session.phase == .confirmed {
                        Text("practice.next.gesture")
                            .font(.footnote)
                            .foregroundStyle(PetrolPaper.graphiteSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 12) {
                if session.phase == .confirmed {
                    Button { session.advance() } label: { Text("practice.next") }
                        .buttonStyle(InkPressStyle())
                        .accessibilityIdentifier("practice.next")
                } else {
                    Button { session.skip() } label: { Text("practice.skip") }
                        .buttonStyle(InkPressStyle(prominent: false))
                        .accessibilityIdentifier("practice.skip")
                }
            }
        }
        .paperCard()
        .accessibilityElement(children: .contain)
    }

    private var statusKey: LocalizedStringKey {
        switch session.phase {
        case .waitingForHand: return "practice.state.waiting"
        case .adjusting: return "practice.state.adjust"
        case .holding: return "practice.state.hold"
        case .confirmed: return "practice.state.correct"
        case .finished: return "practice.finished.title"
        }
    }

    private var spelledWord: some View {
        HStack(spacing: 6) {
            ForEach(Array(session.spelled.enumerated()), id: \.offset) { i, g in
                Text(verbatim: g)
                    .font(Letterface.display(.title3))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .foregroundStyle(i < session.index ? PetrolPaper.petrol : (i == session.index ? PetrolPaper.graphite : PetrolPaper.graphiteSoft))
                    .overlay(alignment: .bottom) {
                        if i == session.index {
                            Rectangle().fill(PetrolPaper.copper).frame(height: 2)
                        }
                    }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(String(format: String(localized: "a11y.spelling"),
                                        session.spelled.joined(separator: " "), session.index + 1)))
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("practice.finished.title")
                .font(Letterface.display(.title2))
                .accessibilityIdentifier("practice.finished")
            Text(session.confirmed.isEmpty
                 ? String(localized: "practice.finished.none")
                 : String(format: String(localized: "practice.finished.body"),
                          session.confirmed.map(\.glyph).joined(separator: " · ")))
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            Button { dismiss() } label: { Text("ui.done") }
                .buttonStyle(InkPressStyle())
                .accessibilityIdentifier("practice.done")
        }
        .paperCard()
    }

    private var cameraMissing: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("lens.blocked.title").font(Letterface.display(.title3))
            Text("lens.blocked.body").font(.body).fixedSize(horizontal: false, vertical: true)
            if let url = URL(string: UIApplication.openSettingsURLString) {
                Link(destination: url) { Text("lens.blocked.action") }
                    .buttonStyle(InkPressStyle())
            }
        }
        .paperCard()
    }
}

/// Handskelett über dem Bild, Ring um die Hand füllt sich mit der Ähnlichkeit; beim Treffer
/// ein kurzer Ring-Impuls (bei „Bewegung reduzieren“: nur der volle Ring).
struct HandOverlay: View {
    let hand: TrackedHand?
    let score: Double
    let confirmed: Bool
    let burst: Bool
    let reduceMotion: Bool

    var body: some View {
        GeometryReader { geo in
            if let hand {
                let pts: [CGPoint] = Self.map(hand, in: geo.size)
                let center: CGPoint = Self.center(of: pts)
                let radius: CGFloat = Self.radius(of: pts, around: center)
                ZStack {
                    Path { p in
                        for (a, b) in HandBones.pairs {
                            p.move(to: pts[a])
                            p.addLine(to: pts[b])
                        }
                    }
                    .stroke(PetrolPaper.paper.opacity(0.9), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    ForEach(0..<pts.count, id: \.self) { i in
                        Circle()
                            .fill(HandBones.tips.contains(i) ? PetrolPaper.paper : PetrolPaper.paper.opacity(0.7))
                            .frame(width: HandBones.tips.contains(i) ? 9 : 5, height: HandBones.tips.contains(i) ? 9 : 5)
                            .position(pts[i])
                    }
                    TraceRing(progress: confirmed ? 1 : score, lineWidth: 5, color: PetrolPaper.paper)
                        .frame(width: radius * 2, height: radius * 2)
                        .position(center)
                    if confirmed, !reduceMotion {
                        Circle()
                            .stroke(PetrolPaper.paper, lineWidth: 3)
                            .frame(width: radius * 2, height: radius * 2)
                            .scaleEffect(burst ? 1.45 : 1)
                            .opacity(burst ? 0 : 0.9)
                            .position(center)
                    }
                }
            }
        }
    }

    /// Schwerpunkt und Ringradius außerhalb des View-Builders (kurze Typecheck-Zeit).
    static func center(of pts: [CGPoint]) -> CGPoint {
        let n = CGFloat(max(pts.count, 1))
        let sx: CGFloat = pts.reduce(0) { $0 + $1.x }
        let sy: CGFloat = pts.reduce(0) { $0 + $1.y }
        return CGPoint(x: sx / n, y: sy / n)
    }

    static func radius(of pts: [CGPoint], around c: CGPoint) -> CGFloat {
        var r: CGFloat = 0
        for p in pts {
            let d: CGFloat = hypot(p.x - c.x, p.y - c.y)
            r = max(r, d)
        }
        return (pts.isEmpty ? 40 : r) * 1.18
    }

    /// Bildpunkte → Ansicht. Kamera: wie „aspect fill“ der Vorschau. Synthetisch: quadratischer
    /// Raum im oberen Teil der Ansicht.
    static func map(_ hand: TrackedHand, in size: CGSize) -> [CGPoint] {
        if let img = hand.imageSize, img.width > 0, img.height > 0 {
            let scale = max(size.width / img.width, size.height / img.height)
            let w = img.width * scale, h = img.height * scale
            let ox = (size.width - w) / 2, oy = (size.height - h) / 2
            return hand.normalized.map { CGPoint(x: ox + $0.x * w, y: oy + $0.y * h) }
        }
        let side = min(size.width, size.height * 0.55)
        let ox = (size.width - side) / 2, oy = size.height * 0.08
        return hand.normalized.map { CGPoint(x: ox + $0.x * side, y: oy + $0.y * side) }
    }
}
