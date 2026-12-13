import AVFoundation
import AudioToolbox
import Foundation
import LumenCore
import Observation
import UIKit

/// Ablauf im Sucher: vorbereiten, Countdown, belichten (Bild wächst live), beenden. Robust gegen
/// verweigerte Kamera, Unterbrechung (Anruf, Multitasking), Hintergrund, Hitze und vollen Speicher.
@MainActor
@Observable
final class FinderModel {
    enum Moment: Equatable {
        case preparing
        case noCamera
        case denied
        case broken
        case ready
        case counting(Int)
        case exposing
        case finishing

        /// Bildschirm wach halten: Auf dem Stativ tippt niemand, und mit der Bildschirmsperre ginge die App
        /// in den Hintergrund und die Belichtung wäre zu Ende.
        var keepsScreenAwake: Bool {
            switch self {
            case .counting, .exposing, .finishing: return true
            default: return false
            }
        }
    }

    /// Warum eine Belichtung vorzeitig endete (Hinweis auf dem Ergebnis bzw. im Sucher).
    enum Halt: Equatable {
        case interrupted, background, heat, lowStorage

        var noteKey: String {
            switch self {
            case .interrupted: return "finder.halt.interrupted"
            case .background: return "finder.halt.background"
            case .heat: return "finder.halt.heat"
            case .lowStorage: return "finder.halt.lowStorage"
            }
        }
    }

    let mode: ShotMode
    private(set) var phase = Moment.preparing
    private(set) var seconds: Double = 0
    private(set) var live: UIImage?
    private(set) var halt: Halt?
    let steady = SteadyMeter()

    @ObservationIgnored let rig = LensRig()
    @ObservationIgnored private let pro: Bool
    @ObservationIgnored private let knobs: UserKnobs
    @ObservationIgnored private let showcase: Bool
    @ObservationIgnored private let lensless: Bool
    @ObservationIgnored private var tap: ExposureTap?
    @ObservationIgnored private weak var glass: AVCaptureVideoPreviewLayer?
    @ObservationIgnored private var guide: LevelGuide?
    /// Lage beim Start der Belichtung; gilt bis zum Ende.
    @ObservationIgnored private var exposedAngle = LevelAngles.upright.photo
    @ObservationIgnored private var feeder: DemoFeeder?
    @ObservationIgnored private var countdownTask: Task<Void, Never>?
    @ObservationIgnored private var watchers: [NSObjectProtocol] = []
    /// Ergebnis an die Werkbank (Ergebnis-Bildschirm).
    @ObservationIgnored var delivered: ((DevelopedRun, Bool, Halt?) -> Void)?

    /// Freier Speicher, unter dem keine Belichtung startet.
    static let minimumFreeBytes: Int64 = 300_000_000

    init(mode: ShotMode, pro: Bool, knobs: UserKnobs, showcase: Bool, lensless: Bool = false) {
        self.lensless = lensless
        self.mode = mode
        self.pro = pro
        self.knobs = knobs
        self.showcase = showcase
    }

    var cap: Double? { AccessRules.secondsCap(pro: pro) }

    func appear() async {
        steady.begin()
        if showcase {
            phase = .ready
            beginExposure()
            return
        }
        guard LensRig.hasCamera, !lensless else { phase = .noCamera; return }
        switch await rig.configure(uhd: AccessRules.longEdge(pro: pro, wantsUHD: knobs.wantsUHD) > 1920,
                                   sixty: knobs.sixtyFrames) {
        case .ready:
            watch()
            rig.run()
            followLevel()
            phase = .ready
        case .denied: phase = .denied
        case .noCamera: phase = .noCamera
        case .failed: phase = .broken
        }
    }

    /// Die Vorschau meldet ihre Ebene; zusammen mit der Kamera folgt sie ab dann der Gerätelage.
    func show(on glass: AVCaptureVideoPreviewLayer) {
        self.glass = glass
        followLevel()
    }

    private func followLevel() {
        guard let camera = rig.camera, let glass else { return }
        guide = LevelGuide(camera: camera, glass: glass)
    }

    func disappear() {
        countdownTask?.cancel()
        if phase == .exposing { finish(ending: .stopped) }
        feeder?.stop()
        rig.onFrame = nil
        rig.halt()
        steady.end()
        watchers.forEach(NotificationCenter.default.removeObserver)
        watchers.removeAll()
    }

    /// Auslöser: Countdown (falls eingestellt), dann Belichtung. Während der Belichtung: Stopp.
    func shutter() {
        switch phase {
        case .ready:
            halt = nil
            if let free = AlbumCourier.volumeFreeBytes(), free < Self.minimumFreeBytes {
                halt = .lowStorage
                return
            }
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            let wait = knobs.countdown
            guard wait > 0 else { return beginExposure() }
            countdownTask = Task { [weak self] in
                for remaining in stride(from: wait, to: 0, by: -1) {
                    self?.phase = .counting(remaining)
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    if Task.isCancelled { return }
                }
                self?.beginExposure()
            }
        case .counting:
            countdownTask?.cancel()
            phase = .ready
        case .exposing:
            finish(ending: .stopped)
        default:
            break
        }
    }

    private func beginExposure() {
        if knobs.shutterSound && !showcase { AudioServicesPlaySystemSound(1108) }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        rig.freezeSettings()
        let rate = showcase ? 30 : rig.framesPerSecond
        let angles = guide?.angles ?? .upright
        exposedAngle = angles.photo
        let fresh = ExposureTap(mode: mode, framesPerSecond: rate, cap: cap,
                                longEdge: AccessRules.longEdge(pro: pro, wantsUHD: knobs.wantsUHD),
                                turn: showcase ? .none : angles.plateTurn(delivered: rig.deliveredAngle),
                                spoolFolder: ReelProcessor.freshSpoolFolder())
        tap = fresh
        seconds = 0
        live = nil
        phase = .exposing
        let intake: (CVPixelBuffer, Double) -> Void = { [weak self] pixels, stamp in
            guard let beat = fresh.ingest(pixels, stamp: stamp) else { return }
            Task { @MainActor in self?.absorbBeat(beat) }
        }
        if showcase {
            feeder = DemoFeeder(clip: mode.demoClip, onFrame: intake)
            feeder?.start()
        } else {
            rig.onFrame = intake
        }
    }

    private func absorbBeat(_ beat: ExposureTap.Beat) {
        guard phase == .exposing else { return }
        seconds = beat.seconds
        if let preview = beat.preview {
            let lie = showcase ? .up : LevelAngles.liveOrientation(screen: guide?.angles.screen ?? exposedAngle, exposed: exposedAngle)
            live = UIImage(cgImage: preview, scale: 1, orientation: lie)
        }
        if beat.capReached { finish(ending: .reachedLimit) }
    }

    /// Belichtung schließen; das Ergebnis geht an den Ergebnis-Bildschirm (auch bei Unterbrechung).
    func finish(ending: RunEnding, because reason: Halt? = nil) {
        guard phase == .exposing, let tap else { return }
        phase = .finishing
        halt = reason
        rig.onFrame = nil
        feeder?.stop()
        rig.thawSettings()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        Task {
            let run = try? await PlateDesk.shared.perform { tap.seal(ending: ending) }
            self.tap = nil
            if let run {
                delivered?(run, ending == .reachedLimit, reason)
            } else {
                phase = .ready
            }
        }
    }

    /// App geht in den Hintergrund: laufende Belichtung sichern, Kamera aus.
    func movedToBackground() {
        if phase == .exposing { finish(ending: .stopped, because: .background) }
        countdownTask?.cancel()
        if case .counting = phase { phase = .ready }
        rig.halt()
    }

    func returnedToForeground() {
        if phase == .ready || phase == .finishing { rig.run() }
    }

    private func watch() {
        let center = NotificationCenter.default
        watchers.append(center.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: rig.session,
                                           queue: .main) { [weak self] _ in
            Task { @MainActor in self?.finish(ending: .stopped, because: .interrupted) }
        })
        watchers.append(center.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: rig.session,
                                           queue: .main) { [weak self] _ in
            Task { @MainActor in self?.finish(ending: .stopped, because: .interrupted) }
        })
        watchers.append(center.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil,
                                           queue: .main) { [weak self] _ in
            guard ProcessInfo.processInfo.thermalState == .critical else { return }
            Task { @MainActor in self?.finish(ending: .stopped, because: .heat) }
        })
    }
}

/// Spielt einen mitgelieferten Clip in Echtzeit in den Sucher (nur Store-Bilder, Startparameter).
/// Gleiche Bildannahme wie die Kamera, damit der Sucher den echten Live-Aufbau zeigt.
final class DemoFeeder {
    private let clip: String
    private let onFrame: (CVPixelBuffer, Double) -> Void
    private var timer: DispatchSourceTimer?
    private var intake: ReelIntake?

    init(clip: String, onFrame: @escaping (CVPixelBuffer, Double) -> Void) {
        self.clip = clip
        self.onFrame = onFrame
    }

    func start() {
        guard let url = DemoGallery.clipURL(clip) else { return }
        Task {
            guard let opened = try? await ReelIntake.open(url) else { return }
            let tick = DispatchSource.makeTimerSource(queue: PlateDesk.shared.queue)
            tick.schedule(deadline: .now(), repeating: 1.0 / 30)
            tick.setEventHandler { [weak self] in
                guard let self else { return }
                guard let frame = try? opened.pull() else {
                    self.timer?.cancel()
                    return
                }
                self.onFrame(frame.pixels, frame.seconds)
            }
            PlateDesk.shared.queue.async {
                self.intake = opened
                self.timer = tick
                tick.resume()
            }
        }
    }

    func stop() {
        PlateDesk.shared.queue.async {
            self.timer?.cancel()
            self.timer = nil
            self.intake?.cancel()
        }
    }
}
