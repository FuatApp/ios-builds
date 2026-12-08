import CoreGraphics
import CoreImage
import Foundation
import LumenCore
import Observation
import UIKit
import UniformTypeIdentifiers

/// Woher eine Belichtung stammt.
enum ExposureOrigin: Equatable { case camera, library, sample }

/// Ein fertiges Langzeitbild auf dem Ergebnis-Bildschirm: Regler, Sichern, Teilen, Entstehungsvideo.
@MainActor
@Observable
final class DevelopSession {
    enum SaveStage: Equatable { case idle, working, saved, failed(CourierSnag) }
    enum MovieStage: Equatable { case idle, rendering, ready(URL), failed }

    let mode: ShotMode
    let origin: ExposureOrigin
    let seconds: Double
    let frames: Int
    /// Die Gratis-Belichtung hat die 15 s erreicht: Hinweiskarte auf Pro.
    let hitFreeLimit: Bool
    let before: UIImage?

    var gain: Float = 1 { didSet { scheduleDevelop() } }
    var blackPoint: Float = 0 { didSet { scheduleDevelop() } }
    private(set) var picture: UIImage?
    private(set) var saveStage = SaveStage.idle
    private(set) var movieStage = MovieStage.idle
    private(set) var archived: ArchivedExposure?
    /// Datei zum Teilen (entwickelt mit den aktuellen Reglern).
    private(set) var shareFile: URL?

    @ObservationIgnored private let run: DevelopedRun
    @ObservationIgnored private var pending: Task<Void, Never>?

    init(run: DevelopedRun, mode: ShotMode, origin: ExposureOrigin, hitFreeLimit: Bool, preview: CGImage?) {
        self.run = run
        self.mode = mode
        self.origin = origin
        seconds = run.report.seconds
        frames = run.report.frames
        self.hitFreeLimit = hitFreeLimit
        before = run.before.map { UIImage(cgImage: $0) }
        picture = preview.map { UIImage(cgImage: $0) }
    }

    var curve: DevelopCurve { DevelopCurve(gain: gain, blackPoint: blackPoint) }
    var hasMakingOf: Bool { run.spool != nil }

    /// Erste Entwicklung und Ablage in der App-Galerie (sofort, damit nichts verloren geht).
    func settle(into archive: ExposureArchive) async {
        await redevelop()
        guard archived == nil, let image = picture?.cgImage else { return }
        let thumb = try? await PlateDesk.shared.perform { [run] in try run.plate.develop(.neutral, longEdge: 480) }
        archived = try? archive.store(picture: image, thumbnail: thumb ?? image, mode: mode, seconds: seconds,
                                      frames: frames)
    }

    private func scheduleDevelop() {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 60_000_000)
            guard !Task.isCancelled else { return }
            await self?.redevelop()
        }
    }

    func redevelop() async {
        let look = curve
        if let image = try? await PlateDesk.shared.perform({ [run] in try run.plate.develop(look, longEdge: 2048) }) {
            picture = UIImage(cgImage: image)
            shareFile = nil
        }
    }

    /// Volle Auflösung, als Datei im gewünschten Format (HEIF 10 Bit nur mit Pro, sonst JPEG).
    func exportFile(heif: Bool) async throws -> URL {
        let look = curve
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("out", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = Self.fileStamp.string(from: Date())
        if heif {
            let url = folder.appendingPathComponent("Lumenspur-\(stamp).heic")
            let written = try? await PlateDesk.shared.perform { [run] () throws -> Bool in
                let size = run.plate.size
                let rgb = try run.plate.linearRGB()
                var rgba = [Float](repeating: 1, count: size.pixelCount * 4)
                for i in 0 ..< size.pixelCount {
                    rgba[i * 4] = look.apply(rgb[i * 3])
                    rgba[i * 4 + 1] = look.apply(rgb[i * 3 + 1])
                    rgba[i * 4 + 2] = look.apply(rgb[i * 3 + 2])
                }
                try Self.writeHEIF10(rgba: rgba, size: size, to: url)
                return true
            }
            if written == true { return url }
        }
        let image = try await PlateDesk.shared.perform { [run] in try run.plate.develop(look, longEdge: nil) }
        let url = folder.appendingPathComponent("Lumenspur-\(stamp).jpg")
        try StillEncoder.writeJPEG(image, to: url, quality: 0.94)
        return url
    }

    func prepareShare(heif: Bool) async {
        shareFile = try? await exportFile(heif: heif)
    }

    /// Sichern in „Fotos“. Fehler bleiben sichtbar und lassen sich wiederholen.
    func saveToPhotos(courier: AlbumCourier, heif: Bool) async -> Bool {
        guard saveStage != .working else { return false }
        saveStage = .working
        do {
            let file = try await exportFile(heif: heif)
            switch await courier.deliver(file, kind: .still) {
            case .success:
                saveStage = .saved
                return true
            case .failure(let snag):
                saveStage = .failed(snag)
            }
        } catch {
            saveStage = .failed(.fileMissing)
        }
        return false
    }

    /// Entstehungsvideo: die Lichtzeichnung baut sich in 12 s auf, danach steht das fertige Bild.
    func renderMakingOf() async {
        guard let spool = run.spool, movieStage != .rendering else { return }
        movieStage = .rendering
        let look = curve
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Lumenspur-\(Self.fileStamp.string(from: Date())).mp4")
        do {
            let final = try await PlateDesk.shared.perform { [run] in try run.plate.develop(look, longEdge: 1920) }
            try await spool.render(to: url, final: final)
            movieStage = .ready(url)
        } catch {
            movieStage = .failed
        }
    }

    func saveMovie(courier: AlbumCourier) async -> CourierSnag? {
        guard case .ready(let url) = movieStage else { return .fileMissing }
        switch await courier.deliver(url, kind: .movie) {
        case .success: return nil
        case .failure(let snag): return snag
        }
    }

    /// Räumt Zwischenstände weg, wenn der Bildschirm geschlossen wird.
    func close() {
        pending?.cancel()
        run.spool?.discard()
    }

    static let fileStamp: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyyMMdd-HHmmss"
        return format
    }()

    /// HEIF mit 10 Bit je Kanal direkt aus den Gleitkommawerten des Stapels (Core Image).
    nonisolated static func writeHEIF10(rgba: [Float], size: PlateSize, to url: URL) throws {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { throw StillTrouble.encoderMissing("sRGB") }
        let data = rgba.withUnsafeBufferPointer { Data(buffer: $0) }
        let image = CIImage(bitmapData: data, bytesPerRow: size.width * 16,
                            size: CGSize(width: size.width, height: size.height), format: .RGBAf, colorSpace: space)
        let context = CIContext(options: [.workingFormat: CIFormat.RGBAh])
        try context.writeHEIF10Representation(of: image, to: url, colorSpace: space, options: [:])
    }

    /// Wandelt ein abgelehntes HEIF in JPEG (für den zweiten Versuch beim Sichern).
    nonisolated static func jpegTwin(of file: URL) throws -> URL {
        guard let image = StillEncoder.load(file) else { throw StillTrouble.encodeFailed("decode") }
        let twin = file.deletingPathExtension().appendingPathExtension("jpg")
        try StillEncoder.writeJPEG(image, to: twin, quality: 0.94)
        return twin
    }
}
