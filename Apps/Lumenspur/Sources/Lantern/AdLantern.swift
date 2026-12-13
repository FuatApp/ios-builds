import Foundation
import Observation
import UIKit
#if canImport(AppTrackingTransparency)
import AppTrackingTransparency
#endif

/// Was die Werbung können muss. Die echte Fassung ist LanternLevelPlay (nur im Release verlinkt),
/// die Tests setzen eine Attrappe ein.
@MainActor
protocol LanternEngine: AnyObject {
    func start(appKey: String, personalized: Bool, done: @escaping @MainActor (Bool) -> Void)
    func updateConsent(personalized: Bool)
    func prepare(interstitial: String?, rewarded: String?)
    /// Pro gekauft: geladene Anzeigen loslassen, nichts mehr nachladen.
    func standDown()
    var fullscreenLoaded: Bool { get }
    var bonusLoaded: Bool { get }
    /// Zeigt das Vollbild; `closed` kommt nach dem Schließen. `false`, wenn nichts geladen war.
    func presentInterstitial(closed: @escaping @MainActor () -> Void) -> Bool
    /// Zeigt das freiwillige Video; `earned` meldet, ob es bis zur Belohnung lief.
    func presentRewarded(earned: @escaping @MainActor (Bool) -> Void) -> Bool
}

/// Liest und erfragt die iOS-Tracking-Erlaubnis.
struct TrackingGate {
    var current: @MainActor () -> TrackStance
    var request: @MainActor () async -> TrackStance

    static let system = TrackingGate(
        current: {
            #if canImport(AppTrackingTransparency)
            return TrackingGate.translate(ATTrackingManager.trackingAuthorizationStatus)
            #else
            return .declined
            #endif
        },
        request: {
            #if canImport(AppTrackingTransparency)
            let now = ATTrackingManager.trackingAuthorizationStatus
            if now != .notDetermined { return TrackingGate.translate(now) }
            return TrackingGate.translate(await ATTrackingManager.requestTrackingAuthorization())
            #else
            return .declined
            #endif
        })

    #if canImport(AppTrackingTransparency)
    static func translate(_ status: ATTrackingManager.AuthorizationStatus) -> TrackStance {
        switch status {
        case .authorized: return .granted
        case .notDetermined: return .undecided
        case .restricted: return .blocked
        case .denied: return .declined
        @unknown default: return .declined
        }
    }
    #endif
}

/// Die Werbung zur Laufzeit. Erscheint nur in der Gratisversion, nie im Sucher, nie während einer
/// Belichtung und nie beim Start.
@MainActor
@Observable
final class AdLantern {
    private(set) var state: LanternState
    private(set) var cadence: SaveCadence
    /// Ein Werbevideo liegt gerade über der App.
    private(set) var onAir = false
    private(set) var bonusReady = false

    @ObservationIgnored let licence: AdKitLicence?
    @ObservationIgnored private let engine: LanternEngine?
    @ObservationIgnored private let gate: TrackingGate
    @ObservationIgnored private let shelf: UserDefaults
    @ObservationIgnored private let now: () -> Date

    static let noticeKey = "lumenspur.lantern.noticeRead"
    static let cadenceKey = "lumenspur.lantern.cadence"

    init(licence granted: AdKitLicence?, engine bridge: LanternEngine?, gate: TrackingGate, shelf: UserDefaults,
         scripted: Bool, now: @escaping () -> Date = { Date() }) {
        self.licence = granted
        self.engine = bridge
        self.gate = gate
        self.shelf = shelf
        self.now = now
        var opening = LanternState(pro: nil, licensed: granted != nil, sdkLinked: bridge != nil, scripted: scripted)
        opening.noticeRead = shelf.bool(forKey: Self.noticeKey)
        opening.stance = gate.current()
        state = opening
        if let data = shelf.data(forKey: Self.cadenceKey),
           let stored = try? JSONDecoder().decode(SaveCadence.self, from: data) {
            cadence = stored
        } else {
            cadence = SaveCadence()
        }
    }

    /// Aufbau in der App: SDK nur, wenn verlinkt und kein Testlauf.
    static func assemble(boot: BootArgs, shelf: UserDefaults) -> AdLantern {
        var engine: LanternEngine?
        #if canImport(IronSource)
        if !boot.scripted { engine = LanternLevelPlay() }
        #endif
        return AdLantern(licence: AdKitLicence.read(Bundle.main.infoDictionary), engine: engine,
                         gate: .system, shelf: shelf, scripted: boot.scripted)
    }

    // MARK: Lesen

    var showsNotice: Bool { state.showsNotice }
    var stance: TrackStance { state.stance }
    /// Einstellungen zeigen den Werbe-Abschnitt nur, wenn Werbung möglich ist.
    var hasAdSection: Bool { state.adsInPlay }

    func bannerSlotID(at spot: LanternSpot) -> String? {
        guard spot.takesBanner, state.canAir, let unit = licence?.bannerID else { return nil }
        return unit
    }

    /// Freiwilliges Video kann angeboten werden.
    var offersRewarded: Bool { state.canAir && bonusReady }

    // MARK: Eingänge

    /// Pro-Status steht fest oder hat sich geändert.
    func proSettled(_ pro: Bool) {
        state.pro = pro
        if pro {
            bonusReady = false
            engine?.standDown()
        } else if state.engine == .running {
            stockUp()
        } else if state.noticeRead && state.stance != .undecided { kindle() }
    }

    /// Knopf „Weiter“ im Hinweis: dann fragt iOS (falls offen), dann startet das SDK.
    func noticeConfirmed() async {
        shelf.set(true, forKey: Self.noticeKey)
        state.noticeRead = true
        state.stance = gate.current()
        if state.asksSystem { state.stance = await gate.request() }
        kindle()
    }

    /// App kommt zurück in den Vordergrund (Einstellungen evtl. geändert).
    func recheckStance() {
        state.stance = gate.current()
        if state.engine == .running { engine?.updateConsent(personalized: state.personalized) }
    }

    /// Ein Bild wurde in „Fotos“ gesichert: vielleicht ein Vollbild, aber nur nach dem Takt.
    func afterSave() {
        guard state.pro == false else { return }
        cadence.countSave()
        let moment = now()
        if cadence.due(now: moment), state.canAir, let engine, engine.fullscreenLoaded {
            onAir = true
            if engine.presentInterstitial(closed: { [weak self] in self?.onAir = false }) {
                cadence.markShown(now: moment)
            } else {
                onAir = false
            }
        }
        storeCadence()
    }

    /// Freiwilliges Video für einen Probe-Gutschein.
    func playRewarded(_ result: @escaping @MainActor (Bool) -> Void) {
        guard offersRewarded, let engine else { return result(false) }
        onAir = true
        let shown = engine.presentRewarded { [weak self] earned in
            self?.onAir = false
            self?.bonusReady = self?.engine?.bonusLoaded ?? false
            result(earned)
        }
        if !shown {
            onAir = false
            result(false)
        }
    }

    /// Fragt nach dem Laden, ob ein Video bereitsteht (das SDK meldet es nicht immer sofort).
    func refreshReadiness() {
        bonusReady = state.canAir && engine?.bonusLoaded == true
    }

    // MARK: Intern

    private func kindle() {
        guard state.readyToStart, let engine, let licence else { return }
        state.engine = .starting
        engine.start(appKey: licence.appKey, personalized: state.personalized) { [weak self] ok in
            guard let owner = self else { return }
            owner.state.engine = ok ? .running : .failed
            owner.stockUp()
        }
    }

    /// Anzeigen laden, nur in der Gratisversion: Wurde Pro gekauft, während das SDK startete, lädt nichts mehr.
    private func stockUp() {
        guard state.canAir, let licence else { return }
        engine?.prepare(interstitial: licence.fullscreenID, rewarded: licence.bonusID)
    }

    private func storeCadence() {
        if let data = try? JSONEncoder().encode(cadence) { shelf.set(data, forKey: Self.cadenceKey) }
    }
}
