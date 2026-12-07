import AVFoundation
import CoreGraphics
import Foundation
import GebaerdeCore

/// Quelle für Handpunkte: Frontkamera + Vision auf dem Gerät oder synthetische Punkte im
/// Simulator. Rückrufe kommen immer auf dem Main-Thread.
@MainActor
protocol HandFeed: AnyObject {
    var onHand: ((TrackedHand?) -> Void)? { get set }
    /// Kamera nicht erlaubt oder nicht vorhanden.
    var onUnavailable: (() -> Void)? { get set }
    var previewSession: AVCaptureSession? { get }
    func start()
    func stop()
    /// Zielbuchstabe; die Kamera ignoriert das, die synthetische Quelle spielt passende Posen.
    func focus(alphabet: Alphabet, glyph: String)
}

/// Ersatz für die Kamera in Simulator und UI-Tests (Launch-Argument -fingraSyntheticHands).
/// Ablauf je Zielbuchstabe: 1,2 s eine falsche Form (damit ein Hinweis erscheint), danach die
/// richtige Form mit leichtem Zittern. Bewegte Buchstaben: Bildfolge, dann kurz keine Hand.
@MainActor
final class SyntheticHandFeed: HandFeed {
    var onHand: ((TrackedHand?) -> Void)?
    var onUnavailable: (() -> Void)?
    var previewSession: AVCaptureSession? { nil }

    private let book: PoseBook
    private var timer: Timer?
    private var tick = 0
    private var alphabet: Alphabet = .asl
    private var glyph: String?
    static let rate = 15.0
    static let decoyTicks = 18

    init(book: PoseBook) {
        self.book = book
    }

    func start() {
        stop()
        let t = Timer(timeInterval: 1.0 / Self.rate, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.step() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func focus(alphabet: Alphabet, glyph: String) {
        self.alphabet = alphabet
        self.glyph = glyph
        tick = 0
    }

    private func step() {
        guard let glyph else {
            onHand?(nil)
            return
        }
        tick += 1
        if let frames = book.frames(alphabet, glyph), !frames.isEmpty {
            let cycle = frames.count + 8
            let i = tick % cycle
            if i < frames.count {
                onHand?(Self.hand(frames[i], bounds: PoseGeometry.bounds(frames), jitter: 0))
            } else {
                onHand?(nil)
            }
            return
        }
        guard let target = book.pose(alphabet, glyph) else {
            onHand?(nil)
            return
        }
        let pose = tick < Self.decoyTicks ? (decoy(for: glyph) ?? target) : target
        let wobble = sin(Double(tick) * 0.7) * 0.004
        onHand?(Self.hand(pose, bounds: PoseGeometry.bounds([pose]), jitter: wobble))
    }

    /// Eine andere, ruhende Handform als „falscher erster Versuch“.
    private func decoy(for glyph: String) -> [CGPoint]? {
        // Bewusst keine Nachbarpaare wie M/N: die liegen so nah beieinander, dass die
        // Fehlform schon als richtig gälte (gemessen in tools/fingra_check.py).
        let preferred = ["A": "S", "B": "C", "C": "O"]
        if let alt = preferred[glyph], let p = book.pose(alphabet, alt) { return p }
        let fallback = glyph == "B" ? "A" : "B"
        return book.pose(alphabet, fallback)
    }

    nonisolated static func hand(_ pts: [CGPoint], bounds b: CGRect, jitter: Double) -> TrackedHand {
        let observation = HandObservation(
            points: pts.enumerated().map { i, p in
                Vec2(Double(p.x) + jitter * Double(i % 3), Double(p.y) - jitter * Double(i % 2))
            },
            confidences: Array(repeating: 0.9, count: pts.count),
            handedness: .right
        )
        let span: CGFloat = max(b.width, b.height, 1e-6)
        // 0,62 statt 0,8: der Ring (größter Punktabstand × 1,18) bleibt so ganz im Bild.
        let k: CGFloat = 0.62 / span
        let normalized: [CGPoint] = pts.map { (p: CGPoint) -> CGPoint in
            // Quadratischer Raum; HandOverlay passt ihn in den oberen Teil der Ansicht ein.
            let x: CGFloat = 0.5 + (p.x - b.midX) * k
            let y: CGFloat = 0.5 - (p.y - b.midY) * k
            return CGPoint(x: x, y: y)
        }
        return TrackedHand(observation: observation, normalized: normalized, imageSize: nil)
    }
}
