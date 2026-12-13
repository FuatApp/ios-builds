import CoreGraphics
import CoreImage
import Foundation
import LumenCore
import Observation
import UIKit
import UniformTypeIdentifiers

/// Woher eine Belichtung stammt.
enum ExposureOrigin: Equatable { case camera, library, sample }

/// Ein fertiges Langzeitbild auf dem Ergebnis-Bildschirm: Regler, Sichern, Teilen, Clip.
@MainActor
@Observable
final class DevelopSession {
    enum SaveStage: Equatable { case idle, working, saved, failed(CourierSnag) }
    enum ClipStage: Equatable { case idle, rendering(Double), ready(URL), failed }
    /// Was der Ergebnis-Bildschirm zeigt: das Foto oder seine Entstehung.
    enum Facet: Hashable { case photo, clip }

    let mode: ShotMode
    let origin: ExposureOrigin
    let seconds: Double
    let frames: Int
    /// Die Gratis-Belichtung hat die 15 s erreicht: Hinweiskarte auf Pro.
    let hitFreeLimit: Bool
    /// Grund, falls die Belichtung nicht vom Nutzer beendet wurde (Anruf, Hintergrund, Hitze).
    let halt: FinderModel.Halt?
    let before: UIImage?

    var facet = Facet.photo
    var gain: Float = 1 { didSet { if gain != oldValue { lookChanged() } } }
    var blackPoint: Float = 0 { didSet { if blackPoint != oldValue { lookChanged() } } }
    private(set) var picture: UIImage?
    private(set) var saveStage = SaveStage.idle
    private(set) var clipStage = ClipStage.idle
    private(set) var clipSave = SaveStage.idle
    private(set) var clipWish: ClipWish?
    /// Zuletzt gemaltes Bild, während der Clip entsteht.
    private(set) var clipFrame: UIImage?
    private(set) var clipPoster: UIImage?
    /// Dieser Clip liegt wirklich in der Galerie (Kopie gelungen).
    private(set) var clipKept = false
    private(set) var archived: ArchivedExposure?
    /// Datei zum Teilen (entwickelt mit den aktuellen Reglern).
    private(set) var shareFile: URL?

    @ObservationIgnored private let run: DevelopedRun
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var clipJob: Task<Void, Never>?
    /// Auch nach einem Abbruch: Der nächste Clip wartet, bis dieser Lauf wirklich zu Ende ist.
    @ObservationIgnored private var lastClipJob: Task<Void, Never>?
    /// In der Galerie liegt schon ein Clip ohne Schriftzug (Pro oder Gutschein).
    @ObservationIgnored private var keptUnsigned = false
    @ObservationIgnored private var settling = false

    init(run: DevelopedRun, mode: ShotMode, origin: ExposureOrigin, hitFreeLimit: Bool, halt: FinderModel.Halt? = nil) {
        self.run = run
        self.mode = mode
        self.origin = origin
        seconds = run.report.seconds
        frames = run.report.frames
        self.hitFreeLimit = hitFreeLimit
        self.halt = halt
        before = run.before.map { UIImage(cgImage: $0) }
    }

    var curve: DevelopCurve { DevelopCurve(gain: gain, blackPoint: blackPoint) }
    var hasClip: Bool { !(run.spool?.steps.isEmpty ?? true) }

    /// Erste Entwicklung und Ablage in der App-Galerie (sofort, damit nichts verloren geht). Endete die
    /// Belichtung im Hintergrund, darf die GPU dort nicht rechnen; der Bildschirm ruft dann beim Zurückkommen erneut.
    func settle(into archive: ExposureArchive) async {
        guard archived == nil, !settling else { return }
        settling = true
        defer { settling = false }
        await redevelop()
        guard archived == nil, let image = picture?.cgImage else { return }
        let thumb = try? await PlateDesk.shared.perform { [run] in try run.plate.develop(.neutral, longEdge: 480) }
        archived = try? archive.store(picture: image, thumbnail: thumb ?? image, mode: mode, seconds: seconds,
                                      frames: frames)
        keepClip(in: archive)
    }

    /// Regler bewegt: Foto neu entwickeln; gesichertes Foto und Clip gelten nicht mehr.
    private func lookChanged() {
        scheduleDevelop()
        dropClip()
        if saveStage == .saved { saveStage = .idle }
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

    // MARK: Clip „So entstand es“

    /// Beginnt den Clip neu; ein laufender wird verworfen. `done` kommt nur bei Erfolg.
    func startClip(_ wish: ClipWish, done: @escaping @MainActor () -> Void) {
        guard let spool = run.spool else { return }
        dropClip()
        clipStage = .rendering(0)
        clipWish = wish
        let look = curve
        let recipe = wish.recipe(seconds: seconds)
        let target = FileManager.default.temporaryDirectory
            .appendingPathComponent("Lumenspur-\(Self.fileStamp.string(from: Date()))-\(UUID().uuidString.prefix(4)).mp4")
        let earlier = lastClipJob
        let job = Task { [weak self, run] in
            await earlier?.value
            do {
                try Task.checkCancellation()
                let final = try await PlateDesk.shared.perform { try run.plate.develop(look, longEdge: 1920) }
                try await StoryClip.write(steps: spool.steps, final: final, look: look, recipe: recipe, to: target,
                                          progress: { [weak self] share, shown in
                    guard let shown else { return }
                    let frame = UIImage(cgImage: shown)
                    Task { @MainActor [weak self] in self?.showProgress(share, frame: frame, wish: wish) }
                })
                guard let self, !Task.isCancelled else {
                    try? FileManager.default.removeItem(at: target)
                    return
                }
                self.clipStage = .ready(target)
                done()
            } catch {
                if !Task.isCancelled { self?.clipStage = .failed }
            }
        }
        clipJob = job
        lastClipJob = job
    }

    private func showProgress(_ share: Double, frame: UIImage, wish: ClipWish) {
        guard clipWish == wish else { return }
        // Standbild kurz vor dem Schluss: Store-Bilder und „Bewegung reduzieren“.
        if share >= 0.62, clipPoster == nil { clipPoster = frame }
        guard case .rendering = clipStage else { return }
        clipStage = .rendering(share)
        clipFrame = frame
    }

    /// Laufenden oder fertigen Clip verwerfen (Regler geändert, andere Fassung, Bildschirm zu).
    func dropClip() {
        clipJob?.cancel()
        clipJob = nil
        if case .ready(let url) = clipStage { try? FileManager.default.removeItem(at: url) }
        clipStage = .idle
        clipWish = nil
        clipFrame = nil
        clipPoster = nil
        clipSave = .idle
        clipKept = false
    }

    /// Legt eine Kopie des fertigen Clips zum Bild in die App-Galerie. Ein Clip ohne Schriftzug wird dort nie durch
    /// einen mit Schriftzug ersetzt. Clips entstehen nur, solange dieses Ergebnis offen ist; darum reicht das Merken hier.
    func keepClip(in archive: ExposureArchive) {
        guard case .ready(let url) = clipStage, let entry = archived, let wish = clipWish else { return }
        if wish.signed && keptUnsigned { return }
        guard archive.attachClip(url, to: entry) else { return }
        clipKept = true
        if !wish.signed { keptUnsigned = true }
    }

    func saveClip(courier: AlbumCourier) async {
        guard case .ready(let url) = clipStage, clipSave != .working else { return }
        clipSave = .working
        let outcome = await courier.deliver(url, kind: .movie)
        // Wurde der Clip inzwischen neu gerechnet, gilt das Ergebnis nicht für den neuen.
        guard clipStage == .ready(url) else { return }
        switch outcome {
        case .success: clipSave = .saved
        case .failure(let snag): clipSave = .failed(snag)
        }
    }

    /// Räumt Zwischenstände weg, wenn der Bildschirm geschlossen wird.
    func close() {
        pending?.cancel()
        dropClip()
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
