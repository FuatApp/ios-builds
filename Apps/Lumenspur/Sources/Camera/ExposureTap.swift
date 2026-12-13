import CoreGraphics
import CoreVideo
import Foundation
import LumenCore

/// Nimmt Live-Bilder (Kamera oder Vorführ-Clip) in einen Stapel auf. Lebt nur auf der PlateDesk-
/// Warteschlange. Der Stapel entsteht beim ersten Bild in dessen Größe; danach bleibt der Speicher gleich.
final class ExposureTap {
    struct Beat {
        let seconds: Double
        let frames: Int
        let preview: CGImage?
        /// Die Gratis-Grenze ist erreicht: die Belichtung soll enden.
        let capReached: Bool
    }

    let mode: ShotMode
    let framesPerSecond: Double
    let cap: Double?
    let longEdge: Int
    /// Drehung ins Aufrechte, für die ganze Belichtung fest.
    let turn: QuarterTurn

    private(set) var plate: ExposurePlate?
    private(set) var before: CGImage?
    private(set) var spool: TimelapseSpool?
    private var origin: Double?
    private var frames = 0
    private var seconds = 0.0
    private var pace = PaceKeeper(interval: 0.12)
    private var closed = false

    init(mode: ShotMode, framesPerSecond: Double, cap: Double?, longEdge: Int, turn: QuarterTurn = .none,
         spoolFolder: URL?) {
        self.mode = mode
        self.framesPerSecond = framesPerSecond
        self.cap = cap
        self.longEdge = longEdge
        self.turn = turn
        spool = spoolFolder.flatMap { try? TimelapseSpool(folder: $0, firstStride: 2) }
    }

    /// Ein Bild aufnehmen; `nil`, wenn die Belichtung schon geschlossen ist oder das Bild nicht passt.
    func ingest(_ pixels: CVPixelBuffer, stamp: Double) -> Beat? {
        guard !closed else { return nil }
        if plate == nil {
            let size = turn.upright(width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels))
                .fitted(longEdge: longEdge)
            plate = PlateFoundry.make(law: mode.law(framesPerSecond: framesPerSecond), size: size)
        }
        guard let plate, (try? plate.absorb(pixels, turn: turn)) != nil else { return nil }
        let start = origin ?? stamp
        origin = start
        frames += 1
        seconds = max(stamp - start, 0) + 1 / max(framesPerSecond, 1)
        if before == nil { before = try? plate.develop(.neutral, longEdge: 1600) }
        try? spool?.offer(at: seconds) { try plate.develop(.neutral, longEdge: ReelProcessor.spoolEdge) }
        let reached = cap.map { seconds >= $0 } ?? false
        let preview = (pace.ready() || reached) ? (try? plate.develop(.neutral, longEdge: ReelProcessor.liveEdge)) : nil
        if reached { closed = true }
        return Beat(seconds: seconds, frames: frames, preview: preview, capReached: reached)
    }

    /// Schließt die Belichtung und liefert das Ergebnis (oder `nil` ohne ein einziges Bild).
    func seal(ending: RunEnding) -> DevelopedRun? {
        closed = true
        guard let plate, plate.absorbed > 0 else {
            spool?.discard()
            return nil
        }
        let report = RunReport(frames: frames, seconds: seconds, ending: ending)
        return DevelopedRun(plate: plate, before: before, report: report, spool: spool)
    }
}
