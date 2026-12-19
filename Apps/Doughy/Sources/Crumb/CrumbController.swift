import AppTrackingTransparency
import Foundation
import Observation
import StoreKit

/// Schnittstelle zum Werbe-SDK. Echt: `CrumbLevelPlayFeed` (nur wenn das Paket gelinkt ist).
/// In Unit-Tests steht hier eine Attrappe.
@MainActor
protocol CrumbBackend: AnyObject {
    /// Initialisiert das SDK. Gibt zurück, ob es bereit ist.
    func boot(appKey: String, personal: Bool) async -> Bool
    /// Datenschutz-Signale nachziehen (Wahl in den Einstellungen oder ATT in iOS geändert).
    func updateConsent(personal: Bool)
}

/// Ablauf des Werbestreifens (ab 1.2):
/// 1. `prepare()` prüft zuerst die Käufe lokal (StoreKit 2 `Transaction.currentEntitlements`, ohne
///    Produktabfrage übers Netz). Erst danach ist irgendetwas sichtbar, ein Abonnent gilt also nie
///    auch nur kurz als Gratisnutzer.
/// 2. `ovenWarm(appActive:)` direkt danach und bei jeder Rückkehr in den Vordergrund: Gratisversion,
///    iOS hat noch nicht gefragt → der iOS-Dialog der App-Tracking-Transparenz kommt sofort, ohne
///    eigene Vorfrage. Bleibt der Stand danach „nicht entschieden" (iOS hat still nichts gezeigt),
///    startet kein SDK, und beim nächsten Aktivwerden wird erneut gefragt.
/// 3. Erst nach der iOS-Antwort startet das SDK, dann das Banner. Passend nur bei „Erlauben".
/// Kauf oder Wiederherstellen (`purchaseStateChanged`) entfernt den Streifen sofort; beim nächsten
/// App-Start ergibt die Kaufprüfung Pro, und das SDK wird nie initialisiert.
@MainActor
@Observable
final class CrumbController {
    enum Stage: Equatable {
        /// Nichts zeigen: Pro, keine Konfiguration, Automation, Käufe noch nicht geprüft, SDK-Fehler.
        case off
        /// Gratis, aber iOS hat die Tracking-Frage noch nicht entschieden: Platz bleibt leer, kein SDK.
        case waitingForSystem
        /// SDK startet, der Platz bleibt leer.
        case starting
        /// Banner darf geladen werden.
        case live(unit: String)
        /// UI-Test: sichtbarer Platz ohne SDK.
        case mock
    }

    static let consentKey = "doughy.crumb.consent"

    private(set) var stage: Stage = .off
    private(set) var consent: CrumbConsent?
    private(set) var tracking: CrumbTracking

    let config: CrumbConfig?
    @ObservationIgnored private let automation: Bool
    @ObservationIgnored private let mockSlot: Bool
    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private let backend: CrumbBackend?
    @ObservationIgnored private let verifyPurchases: () async -> Bool
    @ObservationIgnored private let trackingNow: () -> CrumbTracking
    @ObservationIgnored private let requestTracking: () async -> Void

    @ObservationIgnored private var purchasesVerified = false
    @ObservationIgnored private var isPro = false
    @ObservationIgnored private var booting = false
    @ObservationIgnored private var prompting = false
    @ObservationIgnored private var networkReady = false
    @ObservationIgnored private var networkBroken = false
    @ObservationIgnored private var sentPersonal: Bool?

    init(config: CrumbConfig?,
         automation: Bool,
         mockSlot: Bool,
         store: UserDefaults,
         backend: CrumbBackend?,
         verifyPurchases: @escaping () async -> Bool,
         trackingNow: @escaping () -> CrumbTracking,
         requestTracking: @escaping () async -> Void) {
        self.config = config
        self.automation = automation
        self.mockSlot = mockSlot
        self.store = store
        self.backend = backend
        self.verifyPurchases = verifyPurchases
        self.trackingNow = trackingNow
        self.requestTracking = requestTracking
        consent = store.string(forKey: Self.consentKey).flatMap(CrumbConsent.init(rawValue:))
        tracking = trackingNow()
    }

    /// Ob der Abschnitt „Werbung" in den Einstellungen erscheint.
    var offersSettings: Bool {
        CrumbPolicy.showsStrip(purchasesVerified: purchasesVerified, isPro: isPro,
                                 automation: automation, hasNetwork: hasNetwork,
                                 mockSlot: mockSlot)
    }

    /// Ob gerade passende Werbung angefragt wird (Anzeige in den Einstellungen).
    var personalAds: Bool {
        CrumbPolicy.personalAds(tracking: tracking, consent: consent)
    }

    private var hasNetwork: Bool { config != nil && backend != nil }

    // MARK: Ablauf

    /// Einmal nach dem Onboarding aufrufen (RootTabView). Prüft die Käufe und entscheidet dann.
    func prepare() async {
        guard !purchasesVerified else { return }
        let pro = await verifyPurchases()
        purchasesVerified = true
        isPro = pro
        await advance()
    }

    /// Nach `prepare()` und bei jeder Rückkehr in den Vordergrund. Fragt iOS nach der Tracking-
    /// Erlaubnis, solange iOS das noch nicht entschieden hat; sonst gleicht es nur den Stand ab
    /// (die Antwort kann in den iOS-Einstellungen geändert worden sein). Mehrfach aufrufbar.
    func ovenWarm(appActive: Bool) async {
        tracking = trackingNow()
        if !prompting,
           CrumbPolicy.mayPromptTracking(appActive: appActive, purchasesVerified: purchasesVerified,
                                         isPro: isPro, automation: automation || mockSlot,
                                         hasNetwork: hasNetwork, tracking: tracking) {
            prompting = true
            await requestTracking()
            prompting = false
            // Steht hier weiter „nicht entschieden", hat iOS nichts gezeigt: nichts merken,
            // `advance()` lässt das SDK aus, und das nächste Aktivwerden fragt erneut.
            tracking = trackingNow()
        }
        syncSignals()
        await advance()
    }

    /// Kauf, Wiederherstellen, Ablauf oder Widerruf (Änderung von `SubscriptionManager.isPro`).
    func purchaseStateChanged(isPro pro: Bool) async {
        isPro = pro
        // Ein Kauf vor Abschluss der eigenen Prüfung zählt ebenfalls als geprüft.
        if pro { purchasesVerified = true }
        await advance()
    }

    /// Schalter in den Einstellungen. Kann passende Werbung nur abschalten oder wieder zulassen;
    /// ohne „Erlauben" in iOS bleibt sie allgemein.
    func setInterestAds(_ on: Bool) {
        let newConsent: CrumbConsent = on ? .personal : .neutral
        consent = newConsent
        store.set(newConsent.rawValue, forKey: Self.consentKey)
        syncSignals()
    }

    /// Gibt dem laufenden SDK die aktuellen Signale, aber nur bei echter Änderung.
    private func syncSignals() {
        guard networkReady else { return }
        let personal = personalAds
        guard personal != sentPersonal else { return }
        sentPersonal = personal
        backend?.updateConsent(personal: personal)
    }

    private func advance() async {
        guard offersSettings else {
            stage = .off
            return
        }
        if mockSlot {
            stage = .mock
            return
        }
        guard let config, !networkBroken else {
            stage = .off
            return
        }
        if networkReady {
            stage = .live(unit: config.bannerUnit)
            return
        }
        guard tracking != .undecided else {
            stage = .waitingForSystem
            return
        }
        guard !booting, let backend,
              CrumbPolicy.mayBootNetwork(purchasesVerified: purchasesVerified, isPro: isPro,
                                           automation: automation, config: config, tracking: tracking)
        else { return }
        booting = true
        stage = .starting
        let personal = personalAds
        let ok = await backend.boot(appKey: config.appKey, personal: personal)
        booting = false
        networkReady = ok
        networkBroken = !ok
        if ok { sentPersonal = personal }
        // Während des Starts kann ein Kauf passiert sein: neu bewerten statt blind anzeigen.
        await advance()
    }
}

// MARK: - Echte App

extension CrumbController {
    /// Startargumente der UI-Tests (eigene, nur hier ausgewertet).
    enum TestFlag {
        /// Zeigt den Werbeplatz als Platzhalter, ohne SDK.
        static let mockSlot = "-uitestCrumbSlot"
        /// Tut so, als wäre Pro gekauft (wirkt nur zusammen mit `-uitest`).
        static let fullVersion = "-uitestFullVersion"
    }

    static func live(productIDs: [String]) -> CrumbController {
        let args = CommandLine.arguments
        let uiTest = args.contains("-uitest")
        var automation = uiTest
            || args.contains("-uiScreenshots")
            || args.contains("-reelMode")
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #if DOUGHY_MARKETING
        automation = true
        #endif

        var backend: CrumbBackend?
        #if canImport(IronSource)
        if !automation { backend = CrumbLevelPlayFeed() }
        #endif

        let store: UserDefaults
        if automation {
            store = UserDefaults(suiteName: "doughy.crumb.automation") ?? .standard
            store.removeObject(forKey: consentKey)
        } else {
            store = .standard
        }

        let fakePro = uiTest && args.contains(TestFlag.fullVersion)
        let ids = Set(productIDs)
        return CrumbController(
            config: CrumbConfig(info: Bundle.main.infoDictionary),
            automation: automation,
            mockSlot: uiTest && args.contains(TestFlag.mockSlot),
            store: store,
            backend: backend,
            verifyPurchases: {
                if fakePro { return true }
                // Nur lokal gespeicherte Transaktionen, keine Produktpreise: Streifen und ATT-Dialog
                // hängen damit nie an einer langsamen Netzabfrage.
                for await result in Transaction.currentEntitlements {
                    if case .verified(let transaction) = result,
                       ids.contains(transaction.productID),
                       transaction.revocationDate == nil {
                        return true
                    }
                }
                return false
            },
            trackingNow: {
                switch ATTrackingManager.trackingAuthorizationStatus {
                case .notDetermined: return .undecided
                case .authorized: return .allowed
                default: return .refused
                }
            },
            requestTracking: {
                guard ATTrackingManager.trackingAuthorizationStatus == .notDetermined else { return }
                _ = await ATTrackingManager.requestTrackingAuthorization()
            })
    }
}
