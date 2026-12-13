import CoreGraphics
import Foundation
import LumenCore
import Observation
import UIKit

/// Warum die Pro-Seite aufgeht (bestimmt Überschrift und ob ein Probe-Video angeboten wird).
enum LeafletReason: String, Identifiable {
    case lockedMode, longerExposure, importVideo, makingOf, heif, settings
    var id: String { rawValue }
    var headlineKey: String { "leaflet.reason.\(rawValue)" }
    /// Für Import und langen Clip gibt es einen Probe-Gutschein per freiwilligem Video.
    var allowsVoucher: Bool { self == .importVideo || self == .makingOf }
}

/// Vollbild-Abschnitte über dem Startbildschirm.
enum Cover: Identifiable, Equatable {
    case finder(ShotMode)
    case processing
    case develop

    var id: String {
        switch self {
        case .finder(let mode): return "finder-\(mode.rawValue)"
        case .processing: return "processing"
        case .develop: return "develop"
        }
    }
}

/// Fortschritt beim Rechnen eines Videos (Import oder Beispiel).
struct ImportProgress: Equatable {
    var mode: ShotMode
    var origin: ExposureOrigin
    var fraction: Double = 0
    var seconds: Double = 0
    var preview: UIImage?
    var failed = false

    static func == (a: ImportProgress, b: ImportProgress) -> Bool {
        a.mode == b.mode && a.fraction == b.fraction && a.seconds == b.seconds && a.failed == b.failed
            && a.preview === b.preview
    }
}

/// Zentrale der App: hält Dienste und Ablauf zwischen Start, Sucher, Rechnung und Ergebnis.
@MainActor
@Observable
final class Workbench {
    let boot: BootArgs
    let knobs: UserKnobs
    let keyring: ProKeyring
    let lantern: AdLantern
    let archive: ExposureArchive
    let demos: DemoGallery
    @ObservationIgnored let courier: AlbumCourier

    /// Seiten im Navigationsstapel des Startbildschirms.
    enum Page: Hashable { case shelf, knobs }

    var selected: ShotMode = .lightPaint
    var pages: [Page] = []
    var stage: Cover?
    var leaflet: LeafletReason?
    private(set) var progress: ImportProgress?
    private(set) var develop: DevelopSession?
    private(set) var finder: FinderModel?

    @ObservationIgnored private var importJob: Task<Void, Never>?
    @ObservationIgnored private var stopImport = StopFlag()
    @ObservationIgnored private var showcaseFacet = DevelopSession.Facet.photo

    init(boot: BootArgs) {
        self.boot = boot
        let shelf = boot.scripted ? UserKnobs.scratch(named: "lumenspur.scripted") : .standard
        knobs = UserKnobs(shelf: shelf)
        keyring = ProKeyring(boot: boot)
        if !boot.scripted { LeftoverBroom.sweep() }
        lantern = AdLantern.assemble(boot: boot, shelf: shelf)
        let folder = boot.scripted
            ? FileManager.default.temporaryDirectory.appendingPathComponent("scripted-\(UUID().uuidString)")
            : ExposureArchive.standardFolder()
        archive = ExposureArchive(folder: folder)
        demos = DemoGallery()
        let port: LibraryPort = boot.scripted ? ScriptedLibrary() : PhotosAddPort()
        courier = AlbumCourier(port: port, jpegFallback: DevelopSession.jpegTwin(of:))
        keyring.onChange = { [weak self] pro in self?.proChanged(pro) }
    }

    /// Pro-Status geklärt oder geändert. Wer wegen des 12-Sekunden-Clips gekauft hat, bekommt ihn auch.
    func proChanged(_ pro: Bool) {
        if pro, leaflet == .makingOf { knobs.longClip = true }
        lantern.proSettled(pro)
    }

    var pro: Bool { keyring.unlocked }

    func launch() async {
        await keyring.refresh()
        await keyring.fetchOffer()
        // UI-Tests brauchen die Beispielbilder nicht; die Rechnung würde nur die Warteschlange belegen.
        if !boot.scripted || boot.showcase { await demos.renderAll() }
        if boot.showcase { demos.seed(archive) }
    }

    // MARK: Sucher

    func openFinder(_ mode: ShotMode) {
        guard AccessRules.modeOpen(mode, pro: pro) else { leaflet = .lockedMode; return }
        let model = FinderModel(mode: mode, pro: pro, knobs: knobs, showcase: boot.showcase, lensless: boot.lensless)
        model.delivered = { [weak self] run, limited, halt in
            self?.present(run: run, mode: mode, origin: .camera, hitFreeLimit: limited && !(self?.pro ?? false), halt: halt)
        }
        finder = model
        stage = .finder(mode)
    }

    // MARK: Video rechnen

    func runSample(_ mode: ShotMode) {
        guard AccessRules.modeOpen(mode, pro: pro) else { leaflet = .lockedMode; return }
        guard let url = DemoGallery.clipURL(mode.demoClip) else { return }
        process(url: url, mode: mode, origin: .sample)
    }

    /// Import aus der Mediathek: Pro, der erste Import gratis oder ein Probe-Gutschein.
    func importAllowed(_ mode: ShotMode) -> Bool {
        AccessRules.modeOpen(mode, pro: pro)
            && AccessRules.importOpen(pro: pro, firstImportUsed: knobs.firstImportUsed, vouchers: knobs.vouchers)
    }

    func gateImport(_ mode: ShotMode) -> Bool {
        if !AccessRules.modeOpen(mode, pro: pro) { leaflet = .lockedMode; return false }
        if !importAllowed(mode) { leaflet = .importVideo; return false }
        return true
    }

    func runImport(_ url: URL, mode: ShotMode) {
        // Das Laden aus der Mediathek kann dauern. Ist inzwischen der Sucher oder ein Ergebnis offen, wird es
        // nicht verdrängt; die Kopie wird gelöscht und nichts verbucht.
        guard stage == nil, importAllowed(mode) else {
            if stage == nil { leaflet = .importVideo }
            try? FileManager.default.removeItem(at: url)
            return
        }
        process(url: url, mode: mode, origin: .library)
    }

    /// Verbucht einen gelungenen Import: erst den Gratis-Import, danach einen Gutschein. Ein Video, das sich
    /// nicht lesen ließ oder abgebrochen wurde, kostet nichts.
    func settleImport() {
        guard !pro else { return }
        if !knobs.firstImportUsed { knobs.firstImportUsed = true } else { knobs.vouchers = max(knobs.vouchers - 1, 0) }
    }

    private func process(url: URL, mode: ShotMode, origin: ExposureOrigin) {
        stopImport.raise() // ein älterer Lauf darf kein Ergebnis mehr abliefern
        importJob?.cancel()
        let flag = StopFlag()
        stopImport = flag
        progress = ImportProgress(mode: mode, origin: origin)
        stage = .processing
        let cap = AccessRules.secondsCap(pro: pro)
        let edge = AccessRules.longEdge(pro: pro, wantsUHD: knobs.wantsUHD)
        importJob = Task { [weak self] in
            // Das importierte Video ist eine Kopie im Temp-Ordner; nach der Rechnung wird sie nicht mehr gebraucht.
            defer { if origin == .library { try? FileManager.default.removeItem(at: url) } }
            do {
                let length = (try? await ReelIntake.open(url))?.duration ?? 0
                let run = try await ReelProcessor.process(
                    url: url, mode: mode, longEdge: edge, cap: cap,
                    spoolFolder: ReelProcessor.freshSpoolFolder(),
                    live: { image, pulse in
                        Task { @MainActor in
                            guard let self, !flag.raised, var now = self.progress else { return }
                            now.preview = UIImage(cgImage: image)
                            now.seconds = pulse.seconds
                            let span = cap.map { min($0, length) } ?? length
                            now.fraction = span > 0 ? min(pulse.seconds / span, 1) : 0
                            self.progress = now
                        }
                    },
                    cancelled: { flag.raised })
                guard let self, !flag.raised else {
                    run.spool?.discard()
                    return
                }
                if origin == .library { self.settleImport() }
                let limited = run.report.ending == .reachedLimit && !self.pro
                self.present(run: run, mode: mode, origin: origin, hitFreeLimit: limited)
            } catch {
                if !flag.raised { self?.progress?.failed = true }
            }
        }
    }

    func cancelProcessing() {
        stopImport.raise()
        importJob?.cancel()
        progress = nil
        stage = nil
    }

    // MARK: Ergebnis

    private func present(run: DevelopedRun, mode: ShotMode, origin: ExposureOrigin, hitFreeLimit: Bool,
                         halt: FinderModel.Halt? = nil) {
        let session = DevelopSession(run: run, mode: mode, origin: origin, hitFreeLimit: hitFreeLimit,
                                     halt: halt)
        session.facet = showcaseFacet
        develop?.close()
        develop = session
        finder = nil
        progress = nil
        stage = .develop
        Task { await session.settle(into: archive) }
    }

    /// Für Store-Bilder: Ergebnis eines Beispiel-Clips direkt öffnen.
    func showcaseDevelop(_ mode: ShotMode, facet: DevelopSession.Facet) {
        showcaseFacet = facet
        guard let url = DemoGallery.clipURL(mode.demoClip) else { return }
        process(url: url, mode: mode, origin: .sample)
    }

    func closeDevelop() {
        develop?.close()
        develop = nil
        stage = nil
    }

    func closeFinder() {
        finder?.disappear()
        finder = nil
        stage = nil
    }

    func save(_ session: DevelopSession) async {
        let heif = pro && knobs.format == .heif10
        if await session.saveToPhotos(courier: courier, heif: heif) {
            lantern.afterSave()
        }
    }

    /// Was gerade voreingestellt ist: mit Pro die gewählten Optionen, sonst die Gratis-Fassung.
    var usualClip: ClipWish {
        pro ? ClipWish(long: knobs.longClip, captioned: knobs.clipCaption, signed: false) : .free
    }

    /// Reiter geöffnet: fehlenden Clip rechnen. Einer mit Schriftzug wird ersetzt, wenn inzwischen Pro gilt
    /// (gekauft, während der Reiter zu war).
    func openClip(_ session: DevelopSession) {
        if session.clipStage == .idle || (pro && session.clipWish?.signed == true) {
            makeClip(session, wish: usualClip)
        }
    }

    /// Clip „So entstand es“ rechnen. Was Pro braucht, öffnet ohne Pro und ohne Gutschein die Pro-Seite.
    func makeClip(_ session: DevelopSession, wish: ClipWish) {
        guard AccessRules.clipOpen(wish, pro: pro, vouchers: knobs.vouchers) else {
            leaflet = .makingOf
            return
        }
        // Genau diese Fassung ist schon da oder entsteht gerade.
        if session.clipWish == wish, session.clipStage != .failed { return }
        let paysWithVoucher = wish.needsPro && !pro
        session.startClip(wish) { [weak self] in
            guard let self else { return }
            // Der Gutschein zählt erst, wenn der Clip wirklich fertig ist.
            if paysWithVoucher { self.knobs.vouchers = max(self.knobs.vouchers - 1, 0) }
            session.keepClip(in: self.archive)
        }
    }

    /// Freiwilliges Werbevideo → ein Probe-Gutschein.
    func earnVoucher() {
        lantern.playRewarded { [weak self] earned in
            guard let self, earned else { return }
            self.knobs.vouchers += 1
            self.leaflet = nil
        }
    }
}

/// Abbruch-Signal, das von jeder Warteschlange gelesen werden darf.
final class StopFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    var raised: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func raise() {
        lock.lock()
        value = true
        lock.unlock()
    }
}

/// Mediathek-Attrappe für UI-Tests und Store-Bilder: legt Dateien in einen Temp-Ordner.
final class ScriptedLibrary: LibraryPort {
    func clearance() async -> LibraryClearance { .granted }

    func deposit(_ file: URL, kind: DepositKind) async throws {
        let target = FileManager.default.temporaryDirectory.appendingPathComponent("scripted-photos", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let copy = target.appendingPathComponent(file.lastPathComponent)
        try? FileManager.default.removeItem(at: copy)
        try FileManager.default.copyItem(at: file, to: copy)
    }
}
