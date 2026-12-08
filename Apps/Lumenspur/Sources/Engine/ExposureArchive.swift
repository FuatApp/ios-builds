import CoreGraphics
import Foundation
import LumenCore
import Observation

/// Ein Bild in der App-eigenen Galerie.
struct ArchivedExposure: Codable, Identifiable, Equatable {
    let id: UUID
    let mode: ShotMode
    let seconds: Double
    let frames: Int
    let created: Date
}

/// Lokale Galerie der App: jede fertige Belichtung landet hier sofort als JPEG, bevor sie nach „Fotos“
/// geht. Scheitert das Sichern, ist nichts verloren.
@MainActor
@Observable
final class ExposureArchive {
    private(set) var items: [ArchivedExposure] = []
    @ObservationIgnored let folder: URL

    init(folder: URL) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        reload()
    }

    static func standardFolder() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Exposures", isDirectory: true)
    }

    func pictureURL(_ id: UUID) -> URL { folder.appendingPathComponent("\(id.uuidString).jpg") }
    func thumbURL(_ id: UUID) -> URL { folder.appendingPathComponent("\(id.uuidString)-thumb.jpg") }
    private func notesURL(_ id: UUID) -> URL { folder.appendingPathComponent("\(id.uuidString).json") }

    func reload() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        let decoder = JSONDecoder()
        items = names.filter { $0.hasSuffix(".json") }
            .compactMap { try? Data(contentsOf: folder.appendingPathComponent($0)) }
            .compactMap { try? decoder.decode(ArchivedExposure.self, from: $0) }
            .sorted { $0.created > $1.created }
    }

    /// Legt Bild, Vorschau und Angaben ab; liefert den neuen Eintrag.
    @discardableResult
    func store(picture: CGImage, thumbnail: CGImage, mode: ShotMode, seconds: Double, frames: Int,
               created: Date = Date()) throws -> ArchivedExposure {
        let entry = ArchivedExposure(id: UUID(), mode: mode, seconds: seconds, frames: frames, created: created)
        try StillEncoder.writeJPEG(picture, to: pictureURL(entry.id), quality: 0.93)
        try StillEncoder.writeJPEG(thumbnail, to: thumbURL(entry.id), quality: 0.8)
        try JSONEncoder().encode(entry).write(to: notesURL(entry.id), options: .atomic)
        items.insert(entry, at: 0)
        return entry
    }

    func remove(_ entry: ArchivedExposure) {
        for url in [pictureURL(entry.id), thumbURL(entry.id), notesURL(entry.id)] {
            try? FileManager.default.removeItem(at: url)
        }
        items.removeAll { $0.id == entry.id }
    }
}
