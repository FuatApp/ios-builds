import SwiftUI
import UIKit
import GebaerdeCore

/// Einmal die flache Hand zeigen: Fingra lernt die eigenen Fingerlängen (`Calibration.fromFlatHand`).
struct CalibrationView: View {
    @EnvironmentObject private var model: FingraModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var runner = CalibrationRunner()

    var body: some View {
        ZStack {
            PetrolPaper.petrolNight.ignoresSafeArea()
            if let s = runner.feed?.previewSession {
                CameraPreview(session: s).ignoresSafeArea()
            }
            HandOverlay(hand: runner.hand, score: runner.progress, confirmed: runner.done,
                        burst: false, reduceMotion: reduceMotion)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(PetrolPaper.paper))
                            .foregroundStyle(PetrolPaper.petrol)
                    }
                    .accessibilityLabel(Text("ui.close"))
                    .accessibilityIdentifier("calibrate.close")
                }
                Spacer()
                VStack(alignment: .leading, spacing: 12) {
                    Text(runner.done ? LocalizedStringKey("calibrate.done.title") : LocalizedStringKey("calibrate.title"))
                        .font(Letterface.display(.title2))
                        .accessibilityIdentifier(runner.done ? "calibrate.finished" : "calibrate.heading")
                    Text(runner.done ? LocalizedStringKey("calibrate.done.body") : LocalizedStringKey("calibrate.body"))
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                    if runner.unavailable {
                        Text("lens.blocked.body").font(.callout).foregroundStyle(PetrolPaper.copper)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if runner.done {
                        Button { dismiss() } label: { Text("ui.done") }
                            .buttonStyle(InkPressStyle())
                            .accessibilityIdentifier("calibrate.done")
                    } else if model.calibration != nil {
                        Button {
                            model.calibration = nil
                        } label: { Text("calibrate.reset") }
                            .buttonStyle(InkPressStyle(prominent: false))
                    }
                }
                .paperCard()
            }
            .padding(16)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calibrate.root")
        .onAppear {
            runner.start(feed: model.makeFeed(), alphabet: model.alphabet) { calibration in
                model.calibration = calibration
            }
        }
        .onDisappear { runner.stop() }
    }
}

@MainActor
final class CalibrationRunner: ObservableObject {
    @Published private(set) var hand: TrackedHand?
    @Published private(set) var progress: Double = 0
    @Published private(set) var done = false
    @Published private(set) var unavailable = false
    private(set) var feed: HandFeed?
    private var flatSince: Date?
    static let holdSeconds = 1.0

    func start(feed: HandFeed, alphabet: Alphabet, onCalibrated: @escaping (Calibration) -> Void) {
        guard self.feed == nil else { return }
        self.feed = feed
        feed.onUnavailable = { [weak self] in self?.unavailable = true }
        feed.onHand = { [weak self] tracked in
            guard let self, !self.done else { return }
            self.hand = tracked
            guard let tracked, tracked.observation.isReliable(),
                  let f = FeatureExtractor.features(tracked.observation) else {
                self.flatSince = nil
                self.progress = 0
                return
            }
            // Flache Hand: alle Finger gestreckt und geschlossen.
            let flat = Finger.allCases.allSatisfy { f[Feature.curl($0)] < 0.25 }
                && f[.spreadIM] < 0.35 && f[.spreadMR] < 0.35 && f[.spreadRL] < 0.35
            guard flat else {
                self.flatSince = nil
                self.progress = 0
                return
            }
            let now = Date()
            let start = self.flatSince ?? now
            self.flatSince = start
            self.progress = min(1, now.timeIntervalSince(start) / Self.holdSeconds)
            if self.progress >= 1 {
                self.done = true
                onCalibrated(Calibration.fromFlatHand(tracked.observation))
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                AccessibilityNotification.Announcement(String(localized: "calibrate.done.title")).post()
                feed.stop()
            }
        }
        feed.start()
        // Synthetische Quelle: flache Hand (B) zeigen; die Kamera ignoriert das.
        feed.focus(alphabet: alphabet, glyph: "B")
    }

    func stop() {
        feed?.stop()
        feed?.onHand = nil
        feed?.onUnavailable = nil
    }
}
