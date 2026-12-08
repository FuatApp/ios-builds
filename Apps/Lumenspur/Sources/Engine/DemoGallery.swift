import CoreGraphics
import Foundation
import LumenCore
import Observation
import UIKit

/// Beispielbilder für Moduskacheln, Pro-Seite und Store-Bilder. Sie sind nicht vorgefertigt, sondern
/// werden beim ersten Start mit der App-eigenen Pipeline aus den mitgelieferten Clips gerechnet
/// (Resources/Demo, gerendert mit tools/lumenspur_media.py) und danach zwischengespeichert.
@MainActor
@Observable
final class DemoGallery {
    private(set) var pictures: [String: UIImage] = [:]
    private(set) var finished = false

    /// Clip → Modus, dessen Regel ihn rechnet. „paint“ ist ein zusätzliches Beispiel für die Galerie.
    static let clips: [(clip: String, mode: ShotMode)] =
        ShotMode.allCases.map { (clip: $0.demoClip, mode: $0) } + [(clip: "paint", mode: ShotMode.lightPaint)]

    @ObservationIgnored private let cache: URL
    @ObservationIgnored private var running = false

    init(cache: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("demo-v1", isDirectory: true)) {
        self.cache = cache
    }

    nonisolated static func clipURL(_ name: String) -> URL? { Bundle.main.url(forResource: name, withExtension: "mp4") }

    func picture(for mode: ShotMode) -> UIImage? { pictures[mode.demoClip] }

    /// Rechnet fehlende Beispiele nacheinander (ein Clip zur Zeit, schont den Speicher).
    func renderAll() async {
        guard !running, !finished else { return }
        running = true
        defer { running = false }
        try? FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        for (clip, mode) in Self.clips {
            let stored = cache.appendingPathComponent("\(clip).jpg")
            if let image = StillEncoder.load(stored) {
                pictures[clip] = UIImage(cgImage: image)
                continue
            }
            guard let url = Self.clipURL(clip) else { continue }
            do {
                let run = try await ReelProcessor.process(url: url, mode: mode, longEdge: 1080, cap: nil,
                                                          spoolFolder: nil, live: { _, _ in }, cancelled: { false })
                let image = try await PlateDesk.shared.perform { try run.plate.develop(.neutral, longEdge: nil) }
                try? StillEncoder.writeJPEG(image, to: stored, quality: 0.9)
                pictures[clip] = UIImage(cgImage: image)
            } catch {
                continue
            }
        }
        finished = true
    }

    /// Store-Bilder: legt die Beispiele als Einträge in die (leere Test-)Galerie.
    func seed(_ archive: ExposureArchive) {
        guard archive.items.isEmpty else { return }
        let base = Date(timeIntervalSince1970: 1_796_000_000)
        for (index, entry) in Self.clips.enumerated() {
            guard let image = pictures[entry.clip]?.cgImage else { continue }
            let thumb = image
            try? archive.store(picture: image, thumbnail: thumb, mode: entry.mode, seconds: 6 + Double(index) * 2.5,
                               frames: 180 + index * 30, created: base.addingTimeInterval(Double(index) * -5400))
        }
    }
}
