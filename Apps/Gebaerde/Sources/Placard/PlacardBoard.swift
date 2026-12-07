import Foundation
#if canImport(AppTrackingTransparency)
import AppTrackingTransparency
#endif

/// Anbindung an das Werbe-SDK. Die echte Umsetzung (`LevelPlayPlacard`) gibt es nur, wenn LevelPlay
/// im Build verlinkt ist (Release). Unit-Tests setzen eine Attrappe ein.
@MainActor
protocol PlacardService: AnyObject {
    func start(appKey: String, tailored: Bool, done: @escaping @MainActor (Bool) -> Void)
    func updateConsent(tailored: Bool)
}

/// Ablauf der Werbung in Fingra:
///  1. `ownershipChecked(pro:)` nach der StoreKit-Prüfung beim Start (ein Pro-Kunde ist nie
///     auch nur kurz Gratisnutzer),
///  2. die Werbe-Frage ist beantwortet,
///  3. `PlacardRules.maySpinUp` stimmt zu: erst dann startet das SDK.
/// Kauf oder Wiederherstellen blendet den Platz sofort aus; der nächste Start bleibt ohne SDK.
@MainActor
final class PlacardBoard: ObservableObject {
    enum Display: Equatable {
        /// Kein Platz (Pro, keine Einrichtung, Testlauf oder Käufe ungeprüft).
        case hidden
        /// Die Frage steht am Bannerplatz.
        case asking
        /// SDK startet, der Platz bleibt leer.
        case starting
        /// Banner darf geladen werden.
        case showing(unit: String)
        /// UI-Test: sichtbarer Platzhalter ohne SDK.
        case dummy
    }

    static let choiceKey = "fingra.placard.choice"

    @Published private(set) var phase: Display = .hidden
    @Published private(set) var choice: PlacardChoice?

    let setup: PlacardSetup?
    private let run: PlacardRun
    private let store: UserDefaults
    private let service: PlacardService?
    private let requestTracking: @MainActor () async -> Void
    private let trackingAuthorized: @MainActor () -> Bool

    private var checked = false
    private var pro = false
    private var starting = false
    private var started = false
    private var failed = false

    init(setup: PlacardSetup?,
         run: PlacardRun,
         store: UserDefaults,
         service: PlacardService?,
         requestTracking: @escaping @MainActor () async -> Void,
         trackingAuthorized: @escaping @MainActor () -> Bool) {
        self.setup = setup
        self.run = run
        self.store = store
        self.service = service
        self.requestTracking = requestTracking
        self.trackingAuthorized = trackingAuthorized
        self.choice = store.string(forKey: Self.choiceKey).flatMap(PlacardChoice.init(rawValue:))
    }

    /// Die echte App: Einrichtung aus der Info.plist, LevelPlay nur wenn verlinkt und kein Testlauf.
    static func live() -> PlacardBoard {
        let info = ProcessInfo.processInfo
        let run = PlacardRun(arguments: info.arguments, environment: info.environment)
        var service: PlacardService?
        #if canImport(IronSource)
        if !run.automated { service = LevelPlayPlacard() }
        #endif
        // Testläufe bekommen frische, eigene Defaults: die Frage erscheint jedes Mal neu.
        let store = run.automated ? (UserDefaults(suiteName: "fingra.placard.tests") ?? .standard) : .standard
        if run.automated { store.removeObject(forKey: choiceKey) }
        return PlacardBoard(setup: PlacardSetup(info: Bundle.main.infoDictionary),
                            run: run,
                            store: store,
                            service: service,
                            requestTracking: {
                                #if canImport(AppTrackingTransparency)
                                guard ATTrackingManager.trackingAuthorizationStatus == .notDetermined else { return }
                                _ = await ATTrackingManager.requestTrackingAuthorization()
                                #endif
                            },
                            trackingAuthorized: {
                                #if canImport(AppTrackingTransparency)
                                return ATTrackingManager.trackingAuthorizationStatus == .authorized
                                #else
                                return false
                                #endif
                            })
    }

    /// Ob in den Einstellungen der Abschnitt „Werbung“ erscheint.
    var offersPreference: Bool {
        PlacardRules.holdsSpace(pro: effectivePro, ownershipChecked: checked, automated: run.automated,
                                servable: setup != nil && service != nil, showsDummy: run.showsDummy)
    }

    private var effectivePro: Bool { pro || run.previewsPro }

    // MARK: Eingänge

    /// Einmal nach der Kaufprüfung beim Start.
    func ownershipChecked(pro: Bool) {
        checked = true
        self.pro = pro
        reconsider()
    }

    /// Spätere Änderung des Pro-Status (Kauf, Wiederherstellen, Ablauf).
    func proChanged(_ pro: Bool) {
        self.pro = pro
        reconsider()
    }

    /// Antwort am Bannerplatz oder Schalter „Personalisierte Werbung“.
    func answer(_ newChoice: PlacardChoice) async {
        choice = newChoice
        store.set(newChoice.rawValue, forKey: Self.choiceKey)
        if newChoice == .tailored, !run.automated, !effectivePro, setup != nil {
            await requestTracking()
        }
        if started {
            service?.updateConsent(tailored: PlacardRules.tailoredAllowed(choice: newChoice,
                                                                          trackingAuthorized: trackingAuthorized()))
        }
        reconsider()
    }

    // MARK: Ablauf

    private func reconsider() {
        guard offersPreference else {
            phase = .hidden
            return
        }
        guard let choice else {
            phase = .asking
            return
        }
        if run.showsDummy {
            phase = .dummy
            return
        }
        if started, let setup {
            phase = .showing(unit: setup.bannerUnit)
            return
        }
        phase = failed ? .hidden : .starting
        startIfAllowed(choice: choice)
    }

    private func startIfAllowed(choice: PlacardChoice) {
        guard PlacardRules.maySpinUp(pro: effectivePro, ownershipChecked: checked, automated: run.automated,
                                     setup: setup, choice: choice),
              !starting, !started, !failed, let setup, let service else { return }
        starting = true
        let tailored = PlacardRules.tailoredAllowed(choice: choice, trackingAuthorized: trackingAuthorized())
        service.start(appKey: setup.appKey, tailored: tailored) { [weak self] ok in
            guard let self else { return }
            self.starting = false
            self.started = ok
            self.failed = !ok
            self.reconsider()
        }
    }
}
