import Foundation
#if canImport(AppTrackingTransparency)
import AppTrackingTransparency
#endif

/// Anbindung an das Werbe-SDK. Die echte Umsetzung (`LevelPlayHoarding`) gibt es nur, wenn LevelPlay
/// im Build verlinkt ist (Release). Unit-Tests setzen eine Attrappe ein.
@MainActor
protocol HoardingService: AnyObject {
    func start(appKey: String, tailored: Bool, done: @escaping @MainActor (Bool) -> Void)
    func updateConsent(tailored: Bool)
    /// Nach dem Start: Vollbild und Belohnungsvideo vorladen. `changed` meldet neue Bereitschaft.
    func prepare(interstitialUnit: String?, rewardedUnit: String?, changed: @escaping @MainActor () -> Void)
    var interstitialReady: Bool { get }
    var rewardedReady: Bool { get }
    /// Zeigt das Vollbild; `false`, wenn keins bereit war.
    func showInterstitial(closed: @escaping @MainActor () -> Void) -> Bool
    /// Zeigt das Belohnungsvideo; `finished(true)` nur, wenn die Belohnung verdient wurde.
    func showRewarded(finished: @escaping @MainActor (Bool) -> Void) -> Bool
}

/// Ablauf der Werbung in Krempel:
///  1. `ownershipChecked(pro:)` nach der StoreKit-Prüfung beim Start,
///  2. die Werbe-Frage ist beantwortet,
///  3. `HoardingRules.maySpinUp` stimmt zu: erst dann startet das SDK.
/// Kauf oder Wiederherstellen blendet alles sofort aus.
@MainActor
final class HoardingDesk: ObservableObject {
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

    static let choiceKey = "krempel.hoarding.choice"

    @Published private(set) var phase: Display = .hidden
    @Published private(set) var choice: HoardingChoice?
    @Published private(set) var rewardedReady = false
    @Published private(set) var presenting = false

    let setup: HoardingSetup?
    let run: HoardingRun
    private let store: UserDefaults
    private let service: HoardingService?
    private let requestTracking: @MainActor () async -> Void
    private let trackingAuthorized: @MainActor () -> Bool
    private let clock: @MainActor () -> Date

    private(set) var ledger: InterstitialLedger
    private var checked = false
    private var pro = false
    private var starting = false
    private(set) var started = false
    private var failed = false

    init(setup: HoardingSetup?,
         run: HoardingRun,
         store: UserDefaults,
         service: HoardingService?,
         requestTracking: @escaping @MainActor () async -> Void,
         trackingAuthorized: @escaping @MainActor () -> Bool,
         clock: @escaping @MainActor () -> Date = { Date() }) {
        self.setup = setup
        self.run = run
        self.store = store
        self.service = service
        self.requestTracking = requestTracking
        self.trackingAuthorized = trackingAuthorized
        self.clock = clock
        self.choice = store.string(forKey: Self.choiceKey).flatMap(HoardingChoice.init(rawValue:))
        self.ledger = InterstitialLedger(store: store)
    }

    /// Die echte App: Einrichtung aus der Info.plist, LevelPlay nur wenn verlinkt und kein Testlauf.
    static func live() -> HoardingDesk {
        let info = ProcessInfo.processInfo
        let run = HoardingRun(arguments: info.arguments, environment: info.environment)
        var service: HoardingService?
        #if canImport(IronSource)
        if !run.automated { service = LevelPlayHoarding() }
        #endif
        // Testläufe bekommen frische, eigene Defaults: die Frage erscheint jedes Mal neu.
        let store = run.automated ? (UserDefaults(suiteName: "krempel.hoarding.tests") ?? .standard) : .standard
        if run.automated {
            store.removeObject(forKey: choiceKey)
            store.removeObject(forKey: InterstitialLedger.runsKey)
            store.removeObject(forKey: InterstitialLedger.lastKey)
        }
        return HoardingDesk(setup: HoardingSetup(info: Bundle.main.infoDictionary),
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

    private var effectivePro: Bool { pro || run.previewsPro }

    /// Ob überhaupt Werbung im Spiel ist (Bannerplatz, Einstellungs-Abschnitt).
    var holdsSpace: Bool {
        HoardingRules.holdsSpace(pro: effectivePro, ownershipChecked: checked, automated: run.automated,
                                 servable: setup != nil && service != nil, showsDummy: run.showsDummy)
    }

    /// Ob in den Einstellungen der Abschnitt „Werbung“ erscheint.
    var offersPreference: Bool { holdsSpace }

    /// Bannerplatz an diesem Ort?
    func bannerVisible(at spot: HoardingSpot) -> Bool {
        HoardingRules.bannerVisible(at: spot, holdsSpace: holdsSpace) && phase != .hidden
    }

    func refillOffer(shopping: Bool, rerollUsed: Bool, pro: Bool) -> RefillOffer {
        HoardingRules.refillOffer(pro: pro || effectivePro, shopping: shopping, rerollUsed: rerollUsed,
                                  videoReady: started && rewardedReady && !effectivePro)
    }

    // MARK: Eingänge

    /// Einmal nach der Kaufprüfung beim Start.
    func ownershipChecked(pro: Bool) {
        checked = true
        self.pro = pro
        reconsider()
    }

    /// Spätere Änderung des Pro-Status (Kauf, Wiederherstellen).
    func proChanged(_ pro: Bool) {
        self.pro = pro
        if pro { rewardedReady = false }
        reconsider()
    }

    /// Antwort am Bannerplatz oder Schalter „Personalisierte Werbung“.
    func answer(_ newChoice: HoardingChoice) async {
        choice = newChoice
        store.set(newChoice.rawValue, forKey: Self.choiceKey)
        if HoardingRules.asksTracking(after: newChoice, automated: run.automated, pro: effectivePro,
                                      configured: setup != nil) {
            await requestTracking()
        }
        if started {
            service?.updateConsent(tailored: HoardingRules.tailoredAllowed(choice: newChoice,
                                                                           trackingAuthorized: trackingAuthorized()))
        }
        reconsider()
    }

    /// Ein Lauf ist zu Ende und der Laufende-Screen steht. Zählt den Takt und zeigt ggf. das Vollbild.
    func runFinished() {
        guard !effectivePro else { return }
        ledger.runEnded()
        ledger.save(to: store)
        let now = clock()
        guard HoardingRules.interstitialDue(spot: .runEnd, pro: effectivePro, runsSinceLast: ledger.runsSinceLast,
                                            lastShown: ledger.lastShown, now: now),
              started, let service, service.interstitialReady else { return }
        presenting = true
        let shown = service.showInterstitial { [weak self] in
            self?.presenting = false
        }
        if shown {
            ledger.shown(at: now)
            ledger.save(to: store)
        } else {
            presenting = false
        }
    }

    /// Freiwilliges Video für „Kisten nachfüllen“. `granted(true)` nur nach verdienter Belohnung.
    func playRewarded(granted: @escaping @MainActor (Bool) -> Void) {
        guard !effectivePro, started, let service, service.rewardedReady else {
            granted(false)
            return
        }
        presenting = true
        let shown = service.showRewarded { [weak self] earned in
            self?.presenting = false
            self?.rewardedReady = self?.service?.rewardedReady ?? false
            granted(earned)
        }
        if !shown {
            presenting = false
            granted(false)
        }
    }

    // MARK: Ablauf

    private func reconsider() {
        guard holdsSpace else {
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

    private func startIfAllowed(choice: HoardingChoice) {
        guard HoardingRules.maySpinUp(pro: effectivePro, ownershipChecked: checked, automated: run.automated,
                                      setup: setup, choice: choice),
              !starting, !started, !failed, let setup, let service else { return }
        starting = true
        let tailored = HoardingRules.tailoredAllowed(choice: choice, trackingAuthorized: trackingAuthorized())
        service.start(appKey: setup.appKey, tailored: tailored) { [weak self] ok in
            guard let self else { return }
            self.starting = false
            self.started = ok
            self.failed = !ok
            if ok {
                service.prepare(interstitialUnit: setup.interstitialUnit, rewardedUnit: setup.rewardedUnit) { [weak self] in
                    guard let self else { return }
                    self.rewardedReady = !self.effectivePro && (self.service?.rewardedReady ?? false)
                }
            }
            self.reconsider()
        }
    }
}
