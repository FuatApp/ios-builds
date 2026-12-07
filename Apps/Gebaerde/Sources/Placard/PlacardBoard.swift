import Foundation
#if canImport(AppTrackingTransparency)
import AppTrackingTransparency
#endif

/// Anbindung an das Werbe-SDK. Die echte Umsetzung (`LevelPlayPlacard`) gibt es nur, wenn LevelPlay
/// im Build verlinkt ist (Release). Unit-Tests setzen eine Attrappe ein.
@MainActor
protocol PlacardService: AnyObject {
    func boot(key: String, personalized: Bool, finished: @escaping @MainActor (Bool) -> Void)
    func pushAdPersonalization(_ personalized: Bool)
}

/// Ablauf der Werbung in Fingra:
///  1. `purchasesVerified(hasPro:)` nach der StoreKit-Prüfung beim Start (ein Pro-Kunde ist nie
///     auch nur kurz Gratisnutzer),
///  2. am Bannerplatz steht eine reine Info-Karte mit genau einem Knopf „Weiter“; der löst immer
///     die iOS-Abfrage (App-Tracking-Transparenz) aus, es gibt keine eigene Vorfrage,
///  3. `PlacardRules.maySpinUp` stimmt zu: erst dann startet das SDK, personalisiert nur bei
///     ATT `.authorized`.
/// Kauf oder Wiederherstellen blendet den Platz sofort aus; der nächste Start bleibt ohne SDK.
@MainActor
final class PlacardBoard: ObservableObject {
    enum SpotState: Equatable {
        /// Kein Platz (Pro, keine Einrichtung, Testlauf oder Käufe ungeprüft).
        case hidden
        /// Die Info-Karte steht am Bannerplatz.
        case informing
        /// SDK startet, der Platz bleibt leer.
        case starting
        /// Banner darf geladen werden.
        case showing(unit: String)
        /// UI-Test: sichtbarer Platzhalter ohne SDK.
        case dummy
    }

    static let informedKey = "fingra.placard.informed"

    @Published private(set) var phase: SpotState = .hidden
    @Published private(set) var informed: Bool
    /// Echter iOS-Status der Tracking-Erlaubnis (Einstellungen zeigen genau diesen).
    @Published private(set) var tracking: AdConsentGrant

    let setup: PlacardSetup?
    private let run: PlacardRun
    private let store: UserDefaults
    private let service: PlacardService?
    private let requestTracking: @MainActor () async -> Void
    private let trackingStatus: @MainActor () -> AdConsentGrant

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
         trackingStatus: @escaping @MainActor () -> AdConsentGrant) {
        self.setup = setup
        self.run = run
        self.store = store
        self.service = service
        self.requestTracking = requestTracking
        self.trackingStatus = trackingStatus
        self.informed = store.bool(forKey: Self.informedKey)
        self.tracking = trackingStatus()
    }

    /// Die echte App: Einrichtung aus der Info.plist, LevelPlay nur wenn verlinkt und kein Testlauf.
    static func live() -> PlacardBoard {
        let info = ProcessInfo.processInfo
        let run = PlacardRun(arguments: info.arguments, environment: info.environment)
        var service: PlacardService?
        #if canImport(IronSource)
        if !run.automated { service = LevelPlayPlacard() }
        #endif
        // Testläufe bekommen frische, eigene Defaults: die Info-Karte erscheint jedes Mal neu.
        let store = run.automated ? (UserDefaults(suiteName: "fingra.placard.tests") ?? .standard) : .standard
        if run.automated { store.removeObject(forKey: informedKey) }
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
                            trackingStatus: {
                                #if canImport(AppTrackingTransparency)
                                switch ATTrackingManager.trackingAuthorizationStatus {
                                case .authorized: return .authorized
                                case .denied: return .denied
                                case .restricted: return .restricted
                                default: return .undetermined
                                }
                                #else
                                return .undetermined
                                #endif
                            })
    }

    /// Ob in den Einstellungen der Abschnitt „Werbung“ erscheint.
    var offersPreference: Bool {
        PlacardRules.occupiesSpot(pro: effectivePro, ownershipChecked: checked, automated: run.automated,
                                servable: setup != nil && service != nil, showsDummy: run.showsDummy)
    }

    private var effectivePro: Bool { pro || run.previewsPro }

    // MARK: Eingänge

    /// Einmal nach der Kaufprüfung beim Start.
    func purchasesVerified(hasPro pro: Bool) {
        checked = true
        self.pro = pro
        settleSpot()
    }

    /// Spätere Änderung des Pro-Status (Kauf, Wiederherstellen, Ablauf).
    func tierMoved(toPro pro: Bool) {
        self.pro = pro
        settleSpot()
    }

    /// Knopf „Weiter“ auf der Info-Karte: löst immer die iOS-Abfrage aus (sofern iOS noch fragen
    /// darf), danach startet das Banner. Personalisiert nur, wenn iOS `.authorized` meldet.
    func proceed() async {
        informed = true
        store.set(true, forKey: Self.informedKey)
        if !run.automated, !effectivePro, setup != nil {
            await requestTracking()
        }
        resyncConsentGrant()
        settleSpot()
    }

    /// Einstellungen, solange iOS noch nicht gefragt hat: dieselbe System-Abfrage.
    func askTracking() async {
        guard !run.automated, tracking == .undetermined else { return }
        await requestTracking()
        resyncConsentGrant()
    }

    /// Status neu lesen (App wieder im Vordergrund, Einstellungen geöffnet). Änderungen aus den
    /// iOS-Einstellungen gehen sofort als Einwilligungs-Signal an das laufende SDK.
    func resyncConsentGrant() {
        let now = trackingStatus()
        guard now != tracking else { return }
        tracking = now
        if started {
            service?.pushAdPersonalization(PlacardRules.tailoredAllowed(now))
        }
    }

    // MARK: Ablauf

    private func settleSpot() {
        guard offersPreference else {
            phase = .hidden
            return
        }
        guard informed else {
            phase = .informing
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
        bootWhenPermitted()
    }

    private func bootWhenPermitted() {
        guard PlacardRules.mayBoot(pro: effectivePro, ownershipChecked: checked, automated: run.automated,
                                     setup: setup, informed: informed),
              !starting, !started, !failed, let setup, let service else { return }
        starting = true
        let tailored = PlacardRules.tailoredAllowed(trackingStatus())
        service.boot(key: setup.appKey, personalized: tailored) { [weak self] ok in
            guard let self else { return }
            self.starting = false
            self.started = ok
            self.failed = !ok
            self.settleSpot()
        }
    }
}
