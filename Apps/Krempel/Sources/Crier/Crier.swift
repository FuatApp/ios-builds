import Foundation
import Observation
#if canImport(AppTrackingTransparency)
import AppTrackingTransparency
#endif

/// Leitung zum Werbe-SDK als Bündel von Funktionen statt als Protokoll: der Release-Build füllt sie
/// mit LevelPlay (`LevelPlayCrier.wire()`), Unit-Tests mit Attrappen, sonst bleibt sie `nil`.
struct CrierWire {
    /// App-Key, Zuschnitt erlaubt, Rückmeldung „läuft“.
    var boot: @MainActor (String, Bool, @escaping @MainActor (Bool) -> Void) -> Void
    var consent: @MainActor (Bool) -> Void
    /// Pause- und Clip-Einheit vorladen; der Rückruf meldet jede neue Ladelage.
    var preload: @MainActor (String?, String?, @escaping @MainActor () -> Void) -> Void
    var breakLoaded: @MainActor () -> Bool
    var clipLoaded: @MainActor () -> Bool
    /// Pause zeigen; `false`, wenn keine geladen war. Der Rückruf kommt nach dem Schließen.
    var playBreak: @MainActor (@escaping @MainActor () -> Void) -> Bool
    /// Clip zeigen; der Rückruf meldet, ob die Belohnung verdient wurde.
    var playClip: @MainActor (@escaping @MainActor (Bool) -> Void) -> Bool
}

/// Blick auf die iOS-Tracking-Erlaubnis: lesen und (nur solange offen) einmal fragen lassen.
struct AttProbe {
    var read: @MainActor () -> AttGrant
    /// Zeigt die System-Abfrage und liefert die Antwort.
    var prompt: @MainActor () async -> AttGrant

    static let system = AttProbe(
        read: {
            #if canImport(AppTrackingTransparency)
            return AttGrant(ATTrackingManager.trackingAuthorizationStatus)
            #else
            return .refused
            #endif
        },
        prompt: {
            #if canImport(AppTrackingTransparency)
            let before = AttGrant(ATTrackingManager.trackingAuthorizationStatus)
            guard before == .unasked else { return before }
            return AttGrant(await ATTrackingManager.requestTrackingAuthorization())
            #else
            return .refused
            #endif
        })
}

#if canImport(AppTrackingTransparency)
extension AttGrant {
    /// Übersetzt den iOS-Status; unbekannte künftige Werte gelten als abgelehnt.
    init(_ status: ATTrackingManager.AuthorizationStatus) {
        switch status {
        case .notDetermined: self = .unasked
        case .authorized: self = .allowed
        case .restricted: self = .locked
        default: self = .refused
        }
    }
}
#endif

/// Der Marktschreier zur Laufzeit: hält den Zustand, führt dessen Wünsche aus und spricht mit dem SDK.
/// Eingänge kommen von der App (StoreKit), vom Zettel, vom Laufende und vom Nachfüll-Knopf.
@MainActor
@Observable
final class Crier {
    private(set) var state: CrierState
    private(set) var tally: BreakTally
    /// Ein Clip ist geladen und darf angeboten werden.
    private(set) var clipReady = false
    /// Eine Pause oder ein Clip liegt gerade über dem Spiel.
    private(set) var airing = false

    let licence: StallLicence?
    private let wire: CrierWire?
    private let probe: AttProbe
    private let memory: UserDefaults
    private let clock: @MainActor () -> Date

    init(licence: StallLicence?, flags: CrierFlags, wire: CrierWire?, probe: AttProbe,
         defaults: UserDefaults, clock: @escaping @MainActor () -> Date = { Date() }) {
        self.licence = licence
        self.wire = wire
        self.probe = probe
        self.memory = defaults
        self.clock = clock
        var opening = CrierState(flags: flags, licensed: licence != nil, engineLinked: wire != nil)
        opening.noticeConfirmed = defaults.bool(forKey: Self.noticeKey)
        opening.grant = probe.read()
        state = opening
        tally = BreakTally.load(from: defaults)
    }

    static let noticeKey = "krempel.crier.noticeRead"

    /// Aufbau in der echten App: Lizenz aus der Info.plist, LevelPlay nur wenn verlinkt und kein Testlauf.
    static func live() -> Crier {
        let process = ProcessInfo.processInfo
        let flags = CrierFlags.read(arguments: process.arguments, environment: process.environment)
        var wire: CrierWire?
        #if canImport(IronSource)
        if !flags.scripted { wire = LevelPlayCrier().wire() }
        #endif
        var memory = UserDefaults.standard
        if flags.scripted, let scratch = UserDefaults(suiteName: "krempel.crier.scripted") {
            // Jeder Testlauf beginnt ohne gelesenen Zettel und mit leerem Pausentakt.
            [noticeKey, BreakTally.vaultKey].forEach(scratch.removeObject(forKey:))
            memory = scratch
        }
        return Crier(licence: StallLicence.parse(Bundle.main.infoDictionary), flags: flags,
                     wire: wire, probe: .system, defaults: memory)
    }

    // MARK: Was die Oberfläche liest

    var board: CrierBoard { state.board }
    var grant: AttGrant { state.grant }
    var showsSettingsRows: Bool { state.onStage }

    func posts(at venue: CrierVenue) -> Bool {
        venue.postsBill && board != .none
    }

    func restockDeal(shopping: Bool, used: Bool, pro: Bool) -> RestockDeal {
        RestockDeal.resolve(pro: pro || state.paying, shopping: shopping, used: used,
                            clipLoaded: state.engine == .running && clipReady && !state.paying)
    }

    // MARK: Eingänge

    /// Einmal nach der StoreKit-Prüfung beim Start.
    func verdict(pro: Bool) { feed(.verdict(pro: pro)) }

    /// Pro-Status hat sich geändert (Kauf, Wiederherstellen).
    func tierFlip(pro: Bool) {
        if pro { clipReady = false }
        feed(.tierFlip(pro: pro))
    }

    /// Knopf „Weiter“ auf dem Zettel. Danach fragt iOS (wenn noch offen), dann bootet das SDK.
    func confirmNotice() async {
        memory.set(true, forKey: Self.noticeKey)
        state.absorb(.noticeConfirmed)
        state.absorb(.grant(probe.read()))
        if state.wantsAttPrompt {
            let answer = await probe.prompt()
            state.absorb(.grant(answer))
        }
        rereadGrant()
        act()
    }

    /// Erlaubnis neu lesen (Einstellungen offen, App zurück im Vordergrund) und dem SDK melden.
    func rereadGrant() {
        state.absorb(.grant(probe.read()))
        if state.engine == .running { wire?.consent(state.personal) }
    }

    /// Ein Lauf ist vorbei, der Laufende-Bildschirm steht: Takt zählen, vielleicht Pause.
    func closingBell() {
        guard !state.paying else { return }
        tally.tick()
        tally.store(in: memory)
        let moment = clock()
        guard tally.due(at: .closing, now: moment), state.engine == .running,
              let wire, wire.breakLoaded() else { return }
        airing = true
        if wire.playBreak({ [weak self] in self?.airing = false }) {
            tally.stamp(moment)
            tally.store(in: memory)
        } else {
            airing = false
        }
    }

    /// Freiwilliger Clip für „Kisten nachfüllen“; `reward(true)` nur bei verdienter Belohnung.
    func rollClip(reward: @escaping @MainActor (Bool) -> Void) {
        guard !state.paying, state.engine == .running, let wire, wire.clipLoaded() else {
            reward(false)
            return
        }
        airing = true
        let rolling = wire.playClip { [weak self] earned in
            self?.airing = false
            self?.refreshClip()
            reward(earned)
        }
        if !rolling {
            airing = false
            reward(false)
        }
    }

    // MARK: Ablauf

    private func feed(_ event: CrierEvent) {
        state.absorb(event)
        act()
    }

    /// Führt aus, was der Zustand verlangt: derzeit nur den SDK-Start.
    private func act() {
        guard state.wantsBoot, let wire, let licence else { return }
        state.absorb(.grant(probe.read()))
        state.absorb(.engine(.booting))
        wire.boot(licence.appKey, state.personal) { [weak self] up in
            self?.engineAnswered(up)
        }
    }

    private func engineAnswered(_ up: Bool) {
        state.absorb(.engine(up ? .running : .broken))
        if up, let licence {
            wire?.preload(licence.breakUnit, licence.clipUnit) { [weak self] in self?.refreshClip() }
        }
    }

    /// Clip-Bereitschaft neu lesen; für Pro gibt es nie einen Clip.
    private func refreshClip() {
        clipReady = !state.paying && wire?.clipLoaded() == true
    }
}
