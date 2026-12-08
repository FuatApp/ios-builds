import CoreGraphics
import Foundation
import LumenCore

/// Ergebnis einer Belichtung, bereit zum Entwickeln.
struct DevelopedRun {
    let plate: ExposurePlate
    /// Erstes Bild der Belichtung (für Vorher/Nachher).
    let before: CGImage?
    let report: RunReport
    let spool: TimelapseSpool?
}

/// Rechnet eine Videodatei mit der Rechenregel eines Modus zu einem Langzeitbild.
enum ReelProcessor {
    /// Vorschaugröße während der Rechnung und Größe der Zwischenstände fürs Entstehungsvideo.
    static let liveEdge = 900
    static let spoolEdge = 720

    static func process(url: URL, mode: ShotMode, longEdge: Int, cap: Double?, spoolFolder: URL?,
                        live: @escaping (CGImage, RunPulse) -> Void,
                        cancelled: @escaping () -> Bool) async throws -> DevelopedRun {
        let intake = try await ReelIntake.open(url)
        return try await PlateDesk.shared.perform {
            defer { intake.cancel() }
            let size = ExposureRun.plateSize(for: intake, longEdge: longEdge)
            let plate = PlateFoundry.make(law: mode.law(framesPerSecond: intake.framesPerSecond), size: size)
            let spool = try spoolFolder.map { try TimelapseSpool(folder: $0) }
            var before: CGImage?
            var pace = PaceKeeper(interval: 0.12)
            let run = ExposureRun(intake: intake, plate: plate)
            let report = try run.drain(limit: cap, shouldStop: cancelled) { pulse in
                if before == nil { before = try? plate.develop(.neutral, longEdge: 1600) }
                try? spool?.offer { try plate.develop(.neutral, longEdge: ReelProcessor.spoolEdge) }
                if pace.ready(), let still = try? plate.develop(.neutral, longEdge: ReelProcessor.liveEdge) { live(still, pulse) }
            }
            return DevelopedRun(plate: plate, before: before, report: report, spool: spool)
        }
    }

    /// Ordner für die Zwischenstände einer Belichtung (Caches, wird nach dem Export gelöscht).
    static func freshSpoolFolder() -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("spool-\(UUID().uuidString)", isDirectory: true)
    }
}
