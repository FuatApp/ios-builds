import SwiftUI

/// Drang-Welle: 90 Sekunden „Urge Surfing“. Ein Ring atmet mit (4 s ein, 6 s aus); dazu drei Sätze, die den
/// Drang als Welle beschreiben, die steigt und wieder fällt. Immer frei, nie mit Werbung.
struct WaveExercise: View {
    @Environment(\.dismiss) private var dismiss
    @State private var began: Date?
    /// Testläufe und Store-Bilder: stehendes Bild bei 2,2 s, damit die UI-Automatik nicht auf Ruhe wartet.
    private let still = StartFlags().rehearsal

    static let duration: TimeInterval = 90
    static let breath: TimeInterval = 10

    var body: some View {
        VStack(spacing: 26) {
            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark").font(.headline).padding(10)
                }
                .accessibilityLabel(Text("act.close"))
                .accessibilityIdentifier("wave.close")
            }
            Text("wave.title").font(JarInk.display(30))
            if still {
                stage(elapsed: 2.2)
            } else {
                TimelineView(.periodic(from: .now, by: 0.1)) { timeline in
                    stage(elapsed: began.map { timeline.date.timeIntervalSince($0) } ?? 0)
                }
            }
            Spacer()
            Text("wave.footer").font(.footnote).opacity(0.7).multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(JarInk.aubergine.ignoresSafeArea())
        .foregroundStyle(JarInk.sugar)
        .onAppear { began = Date() }
    }

    private func stage(elapsed: TimeInterval) -> some View {
        VStack(spacing: 26) {
            ring(elapsed: elapsed)
            Text(LocalizedStringKey(WaveExercise.cue(elapsed)))
                .font(.title3)
                .multilineTextAlignment(.center)
                .frame(minHeight: 60)
            Text(LocalizedStringKey(WaveExercise.thought(elapsed)))
                .font(.subheadline)
                .opacity(0.8)
                .multilineTextAlignment(.center)
                .frame(minHeight: 66)
            ProgressView(value: min(elapsed, WaveExercise.duration), total: WaveExercise.duration)
                .tint(JarInk.mint)
        }
    }

    private func ring(elapsed: TimeInterval) -> some View {
        let scale = WaveExercise.swell(elapsed)
        return ZStack {
            Circle().stroke(JarInk.mint.opacity(0.25), lineWidth: 2).frame(width: 230, height: 230)
            Circle()
                .fill(JarInk.mint.opacity(0.18))
                .frame(width: 230, height: 230)
                .scaleEffect(0.45 + 0.55 * scale)
            Circle()
                .stroke(JarInk.mint, lineWidth: 3)
                .frame(width: 230, height: 230)
                .scaleEffect(0.45 + 0.55 * scale)
        }
        .accessibilityHidden(true)
    }

    /// 0…1: 4 s steigend (einatmen), 6 s fallend (ausatmen), weich.
    static func swell(_ elapsed: TimeInterval) -> Double {
        guard elapsed < duration else { return 0 }
        let phase = elapsed.truncatingRemainder(dividingBy: breath)
        let raw = phase < 4 ? phase / 4 : 1 - (phase - 4) / 6
        return 0.5 - 0.5 * cos(raw * .pi)
    }

    static func cue(_ elapsed: TimeInterval) -> String {
        if elapsed >= duration { return "wave.cue.done" }
        return elapsed.truncatingRemainder(dividingBy: breath) < 4 ? "wave.cue.in" : "wave.cue.out"
    }

    static func thought(_ elapsed: TimeInterval) -> String {
        switch elapsed {
        case ..<30: return "wave.thought.1"
        case ..<60: return "wave.thought.2"
        case ..<duration: return "wave.thought.3"
        default: return "wave.thought.done"
        }
    }
}
