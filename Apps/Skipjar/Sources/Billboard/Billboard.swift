import Foundation
import Observation
#if canImport(AppTrackingTransparency)
import AppTrackingTransparency
#endif

/// Was ein Werbe-SDK für Skipjar können muss. Echte Fassung: IronPipe (nur im Release-Build verlinkt).
@MainActor
protocol AdPipe: AnyObject {
    func boot(appKey: String, personal: Bool, finished: @escaping @MainActor (Bool) -> Void)
    func setPersonal(_ personal: Bool)
    func warmUp(fullscreenUnit: String, videoUnit: String)
    var fullscreenReady: Bool { get }
    var videoReady: Bool { get }
    /// `false`, wenn nichts geladen war. `after` kommt nach dem Schließen.
    func showFullscreen(after: @escaping @MainActor () -> Void) -> Bool
    /// `rewarded` meldet, ob das Video bis zur Belohnung lief.
    func showVideo(rewarded: @escaping @MainActor (Bool) -> Void) -> Bool
}

/// Zugriff auf die iOS-Tracking-Erlaubnis, in Tests austauschbar.
struct TrackingAsk {
    var peek: @MainActor () -> TrackingAnswer
    var ask: @MainActor () async -> TrackingAnswer

    static let device = TrackingAsk(
        peek: {
            #if canImport(AppTrackingTransparency)
            return TrackingAsk.answer(for: ATTrackingManager.trackingAuthorizationStatus)
            #else
            return .no
            #endif
        },
        ask: {
            #if canImport(AppTrackingTransparency)
            // Ist schon entschieden, liefert iOS den Stand ohne erneute Frage.
            let decided = await ATTrackingManager.requestTrackingAuthorization()
            return TrackingAsk.answer(for: decided)
            #else
            return .no
            #endif
        })

    #if canImport(AppTrackingTransparency)
    static func answer(for status: ATTrackingManager.AuthorizationStatus) -> TrackingAnswer {
        switch status {
        case .notDetermined: return .open
        case .authorized: return .yes
        case .restricted: return .locked
        default: return .no
        }
    }
    #endif
}

/// Werbung der Gratisversion. Nie beim Start, nie im Begleiter oder in der Drang-Welle.
@MainActor
@Observable
final class Billboard {
    private(set) var gate: BillboardGate
    private(set) var rhythm: ShareRhythm
    /// Ein Vollbild oder Video liegt gerade über der App.
    private(set) var covering = false
    private(set) var videoOffered = false

    @ObservationIgnored let keys: BillboardKeys?
    @ObservationIgnored private let pipe: AdPipe?
    @ObservationIgnored private let tracking: TrackingAsk
    @ObservationIgnored private let memory: UserDefaults
    @ObservationIgnored private let clock: () -> Date

    static let noticeFlag = "skipjar.billboard.noticeSeen"
    static let rhythmBlob = "skipjar.billboard.rhythm"

    init(keys: BillboardKeys?, pipe: AdPipe?, tracking: TrackingAsk, defaults: UserDefaults, rehearsal: Bool,
         clock: @escaping () -> Date = { Date() }) {
        self.keys = keys
        self.pipe = pipe
        self.tracking = tracking
        memory = defaults
        self.clock = clock
        gate = BillboardGate(pro: nil, hasKeys: keys != nil, sdkLinked: pipe != nil, rehearsal: rehearsal,
                             noticeSeen: memory.bool(forKey: Billboard.noticeFlag), answer: tracking.peek())
        if let blob = memory.data(forKey: Billboard.rhythmBlob), let saved = try? JSONDecoder().decode(ShareRhythm.self, from: blob) {
            rhythm = saved
        } else {
            rhythm = ShareRhythm()
        }
    }

    /// Aufbau für die App: SDK nur im Release-Build und nie im Testlauf.
    static func forApp(flags: StartFlags) -> Billboard {
        var pipe: AdPipe?
        #if canImport(IronSource)
        if !flags.rehearsal { pipe = IronPipe() }
        #endif
        return Billboard(keys: BillboardKeys.from(Bundle.main.infoDictionary), pipe: pipe, tracking: .device,
                         defaults: .standard, rehearsal: flags.rehearsal)
    }

    // MARK: Abfragen

    var wantsNotice: Bool { gate.wantsNotice }
    var answer: TrackingAnswer { gate.answer }
    var showsSettingsRow: Bool { gate.adsPossible }

    func bannerUnit(for spot: AdSpot) -> String? {
        guard spot.carriesBanner, gate.mayShow else { return nil }
        return keys?.banner
    }

    // MARK: Ereignisse

    func settlePro(_ pro: Bool) {
        gate.pro = pro
        if pro {
            videoOffered = false
        } else {
            startPipeWhenAllowed()
        }
    }

    /// Hinweis bestätigt: iOS fragt (falls offen), dann startet das SDK.
    func noticeAccepted() async {
        memory.set(true, forKey: Billboard.noticeFlag)
        gate.noticeSeen = true
        gate.answer = tracking.peek()
        if gate.asksTracking { gate.answer = await tracking.ask() }
        startPipeWhenAllowed()
    }

    /// Zurück im Vordergrund: Erlaubnis kann sich in den Einstellungen geändert haben.
    func cameBack() {
        gate.answer = tracking.peek()
        if gate.pipe == .live { pipe?.setPersonal(gate.personal) }
        refreshVideoOffer()
    }

    /// Eine Karte wurde geteilt; vielleicht folgt ein Vollbild, aber nur im Takt.
    func cardShared() {
        guard gate.pro == false else { return }
        rhythm.countShare()
        let instant = clock()
        if rhythm.isDue(at: instant), gate.mayShow, let pipe, pipe.fullscreenReady {
            covering = true
            if pipe.showFullscreen(after: { [weak self] in self?.covering = false }) {
                rhythm.markShown(at: instant)
            } else {
                covering = false
            }
        }
        if let blob = try? JSONEncoder().encode(rhythm) { memory.set(blob, forKey: Billboard.rhythmBlob) }
    }

    func refreshVideoOffer() {
        videoOffered = gate.mayShow && pipe?.videoReady == true
    }

    /// Freiwilliges Video für drei weitere Begleiter-Nachrichten heute.
    func playVideo(_ done: @escaping @MainActor (Bool) -> Void) {
        guard videoOffered, let pipe else {
            done(false)
            return
        }
        covering = true
        let started = pipe.showVideo { [weak self] earned in
            self?.covering = false
            self?.refreshVideoOffer()
            done(earned)
        }
        if !started {
            covering = false
            done(false)
        }
    }

    // MARK: Intern

    private func startPipeWhenAllowed() {
        guard gate.mayBoot, let pipe, let keys else { return }
        gate.pipe = .booting
        pipe.boot(appKey: keys.appKey, personal: gate.personal) { [weak self] ok in
            guard let board = self else { return }
            board.gate.pipe = ok ? .live : .failed
            if ok { pipe.warmUp(fullscreenUnit: keys.interstitial, videoUnit: keys.rewarded) }
            board.refreshVideoOffer()
        }
    }
}
