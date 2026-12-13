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
    /// Vorschaugröße während der Rechnung und Größe der Zwischenstände für den Clip.
    static let liveEdge = 900
    static let spoolEdge = 960

    static func process(url: URL, mode: ShotMode, longEdge: Int, cap: Double?, spoolFolder: URL?,
                        live: @escaping (CGImage, RunPulse) -> Void,
                        cancelled: @escaping () -> Bool) async throws -> DevelopedRun {
        let intake = try await ReelIntake.open(url)
        return try await PlateDesk.shared.perform {
            defer { intake.cancel() }
            let size = ExposureRun.plateSize(for: intake, longEdge: longEdge)
            let plate = PlateFoundry.make(law: mode.law(framesPerSecond: intake.framesPerSecond), size: size)
            let spool = try spoolFolder.map { try TimelapseSpool(folder: $0, firstStride: 2) }
            var before: CGImage?
            var pace = PaceKeeper(interval: 0.12)
            let run = ExposureRun(intake: intake, plate: plate)
            do {
                let report = try run.drain(limit: cap, shouldStop: cancelled) { pulse in
                    if before == nil { before = try? plate.develop(.neutral, longEdge: 1600) }
                    try? spool?.offer(at: pulse.seconds) { try plate.develop(.neutral, longEdge: ReelProcessor.spoolEdge) }
                    if pace.ready(), let still = try? plate.develop(.neutral, longEdge: ReelProcessor.liveEdge) { live(still, pulse) }
                }
                // Abgebrochen oder ein Video ohne lesbares Bild: kein Ergebnis, keine Reste auf der Platte.
                if cancelled() { throw CancellationError() }
                guard report.frames > 0 else { throw IntakeTrouble.emptySequence }
                return DevelopedRun(plate: plate, before: before, report: report, spool: spool)
            } catch {
                spool?.discard()
                throw error
            }
        }
    }

    /// Ordner für die Zwischenstände einer Belichtung (Caches, wird nach dem Export gelöscht).
    static func freshSpoolFolder() -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("spool-\(UUID().uuidString)", isDirectory: true)
    }
}

/// Räumt beim Start weg, was ein früherer Lauf liegen ließ (beendet oder abgestürzt, während gerechnet
/// wurde): Zwischenstände, Kopien importierter Videos, Dateien zum Teilen. Die Galerie liegt woanders.
enum LeftoverBroom {
    static func stale(caches: URL, temp: URL) -> [URL] {
        func names(_ place: URL) -> [URL] {
            (try? FileManager.default.contentsOfDirectory(at: place, includingPropertiesForKeys: nil)) ?? []
        }
        return names(caches).filter { $0.lastPathComponent.hasPrefix("spool-") }
            + names(temp).filter { item in
                let name = item.lastPathComponent
                return name == "imports" || name == "out" || (name.hasPrefix("Lumenspur-") && item.pathExtension == "mp4")
            }
    }

    static func sweep() {
        let old = stale(caches: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0],
                        temp: FileManager.default.temporaryDirectory)
        guard !old.isEmpty else { return }
        DispatchQueue.global(qos: .utility).async {
            for item in old { try? FileManager.default.removeItem(at: item) }
        }
    }
}
