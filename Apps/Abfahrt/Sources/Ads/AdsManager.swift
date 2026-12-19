import Foundation
import SwiftUI
import UIKit
import StoreKit
import AppTrackingTransparency

/// Zugang zum iOS-Tracking-Stand und zum App-Zustand. Im Unit-Test austauschbar, damit der
/// Ablauf (Frage → Antwort → SDK) ohne echten Systemdialog prüfbar ist.
struct TrackingDoor {
    var read: @MainActor () -> IdfaReply
    var ask: @MainActor () async -> Void
    var appActive: @MainActor () -> Bool

    static var live: TrackingDoor {
        TrackingDoor(read: { TrackingDoor.answer(for: ATTrackingManager.trackingAuthorizationStatus) },
                     ask: { _ = await ATTrackingManager.requestTrackingAuthorization() },
                     appActive: { UIApplication.shared.applicationState == .active })
    }

    static func answer(for status: ATTrackingManager.AuthorizationStatus) -> IdfaReply {
        switch status {
        case .notDetermined: return .open
        case .authorized: return .allowed
        default: return .refused
        }
    }
}

/// Einzige Stelle, die einen Werbe-Provider erzeugt. Jede Entscheidung läuft über `AdGate`.
/// Solange `AdGate.decide` nicht `.run` liefert, wird kein SDK (LevelPlay oder Start.io) angesprochen.
/// Anbieter-Schalter: Info.plist `AbfahrtAdProvider` = levelplay | startio | none.
@MainActor
final class AdsManager: NSObject, ObservableObject {
    @Published private(set) var decision: AdDecision = .off(.noAppID)
    /// SDK-Start abgeschlossen (Completion ohne Fehler) — erst dann Werbeflächen zeigen.
    @Published private(set) var sdkReady = false
    @Published private(set) var region: AdRegion?
    @Published private(set) var consent: AdConsent?
    /// Letzter bekannter iOS-Tracking-Stand.
    @Published private(set) var tracking: IdfaReply = .open

    /// Aufgelöste Konfiguration aus Info.plist. nil → Werbung komplett aus.
    let config: AdConfig?

    private let defaults: UserDefaults
    private let automation: Bool
    private let door: TrackingDoor
    /// Pause vor dem iOS-Dialog, damit das Dashboard steht und der Dialog nicht im Start-Übergang untergeht.
    private let askDelay: UInt64
    private let providerFactory: @MainActor (AdConfig) -> AdProvider?
    private var isPro = true
    private var sdkStartCalled = false
    private var askingTracking = false
    private var provider: AdProvider?

    private enum Key {
        static let consent = "ads.consent"
        static let consentTime = "ads.consentTimestamp"
        static let lastInterstitial = "ads.lastInterstitial"
    }

    /// UI-Tests, Screenshots und der Unit-Test-Host bekommen nie Werbung.
    static var isAutomation: Bool {
        LaunchFlags.isAutomation || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// Welche SDKs dieser Build tatsächlich enthält.
    static var compiledProviders: Set<AdProviderKind> {
        var kinds: Set<AdProviderKind> = []
        #if canImport(IronSource)
        kinds.insert(.levelplay)
        #endif
        #if canImport(StartApp)
        kinds.insert(.startio)
        #endif
        return kinds
    }

    /// `automation`, `door`, `region`, `providerFactory` und `askDelay` nur für Unit-Tests überschreiben.
    init(defaults: UserDefaults = .standard,
         bundle: Bundle = .main,
         automation: Bool? = nil,
         door: TrackingDoor = .live,
         region: AdRegion? = nil,
         askDelay: UInt64 = 700_000_000,
         providerFactory: (@MainActor (AdConfig) -> AdProvider?)? = nil) {
        self.defaults = defaults
        self.automation = automation ?? Self.isAutomation
        self.door = door
        self.region = region
        self.askDelay = askDelay
        self.providerFactory = providerFactory ?? { Self.makeProvider(for: $0) }
        self.config = AdGate.resolveConfig(
            provider: bundle.object(forInfoDictionaryKey: "AbfahrtAdProvider"),
            startioAppID: bundle.object(forInfoDictionaryKey: "AbfahrtStartioAppID"),
            levelPlayAppKey: bundle.object(forInfoDictionaryKey: "AbfahrtLevelPlayAppKey"),
            levelPlayBannerUnit: bundle.object(forInfoDictionaryKey: "AbfahrtLevelPlayBannerUnit"),
            levelPlayInterstitialUnit: bundle.object(forInfoDictionaryKey: "AbfahrtLevelPlayInterUnit"),
            compiled: Self.compiledProviders)
        if let raw = defaults.string(forKey: Key.consent) {
            self.consent = AdConsent(rawValue: raw)
        }
        super.init()
    }

    /// Werbung grundsätzlich möglich (Anbieter + IDs gesetzt, keine Automation) — für die Einstellungen.
    var isConfigured: Bool { config != nil && !automation }

    /// Name des aktiven Werbepartners für Einwilligung und Einstellungen.
    var partnerName: String { (config?.provider ?? .levelplay).partnerName }

    /// Eigene Einwilligungsabfrage anzeigen?
    var needsConsentAnswer: Bool { decision == .askConsent }

    /// Wirksamer Stand für den Schalter „Personalisierte Werbung".
    var personalizedEnabled: Bool {
        if tracking == .refused { return false }
        switch consent {
        case .personalized: return true
        case .nonPersonalized: return false
        case nil: return region == .noConsentRequired
        }
    }

    /// iOS-Tracking abgelehnt: Werbung bleibt nicht personalisiert, der Schalter verweist auf iOS.
    var trackingRefused: Bool { tracking == .refused }

    func mayShowBanner(_ placement: AdPlacement) -> Bool {
        AdGate.mayShowBanner(placement, decision: decision, sdkReady: sdkReady)
            && (config?.hasBanner ?? false) && provider != nil
    }

    // MARK: Banner (nur für AdViews)

    func makeBanner() -> UIView? {
        guard mayShowBanner(.tripsBanner) else { return nil }
        return provider?.makeBanner()
    }

    func loadBanner(_ banner: UIView, presenter: UIViewController?) {
        guard mayShowBanner(.tripsBanner) else { return }
        provider?.loadBanner(banner, presenter: presenter)
    }

    func destroyBanner(_ banner: UIView) {
        provider?.destroyBanner(banner)
    }

    // MARK: Zustand

    /// Bei jedem Vordergrund und bei jeder Pro-Änderung aufrufen (nach `ProStore.syncEntitlement()`).
    /// Gratis-Version: zuerst fragt iOS nach Tracking (einmal, solange keine Antwort vorliegt),
    /// erst danach Region, eigene Abfrage und SDK-Start.
    func update(isPro: Bool) async {
        self.isPro = isPro
        // Erst ohne Regionsabfrage prüfen: Pro/Automation/fehlende Konfiguration schalten sofort ab.
        let quick = AdGate.decide(isPro: isPro, isAutomation: automation, config: config,
                                  region: .noConsentRequired, consent: .nonPersonalized)
        if case .off = quick {
            decision = quick
            provider?.dropInterstitial()
            return
        }
        await askTrackingIfDue()
        if region == nil {
            region = await Self.detectRegion()
        }
        decide()
        startIfAllowed()
    }

    /// Antwort aus der eigenen Abfrage oder dem Schalter in den Einstellungen.
    func setConsent(_ value: AdConsent) async {
        consent = value
        defaults.set(value.rawValue, forKey: Key.consent)
        defaults.set(Int(Date().timeIntervalSince1970), forKey: Key.consentTime)
        decide()
        startIfAllowed()
    }

    /// iOS-Dialog, sobald die Gratis-Version im Vordergrund steht und iOS noch keine Antwort hat.
    /// Mehrfachaufrufe (Vordergrund + Pro-Änderung) lösen nur einen Dialog aus. Bleibt der Stand
    /// danach offen (iOS hat den Dialog still nicht gezeigt), gilt nichts als erledigt: kein SDK,
    /// beim nächsten Vordergrund fragt iOS erneut.
    private func askTrackingIfDue() async {
        tracking = door.read()
        guard !askingTracking,
              AdGate.shouldAskTracking(isPro: isPro, isAutomation: automation, hasConfig: config != nil,
                                       appActive: door.appActive(), tracking: tracking) else { return }
        askingTracking = true
        defer { askingTracking = false }
        if askDelay > 0 { try? await Task.sleep(nanoseconds: askDelay) }
        // Während der Pause kann die App verlassen oder Pro gekauft worden sein.
        guard door.appActive(), !isPro else { return }
        await door.ask()
        tracking = door.read()
    }

    private func decide() {
        let before = decision
        decision = AdGate.decide(isPro: isPro, isAutomation: automation, config: config,
                                 region: region ?? .consentRequired, consent: consent, tracking: tracking)
        if !decision.allowsSDK { provider?.dropInterstitial() }
        // Laufendes SDK: geänderte Einwilligung oder geänderter iOS-Stand sofort weitergeben.
        if sdkStartCalled, decision != before, case .run(let personalized) = decision {
            provider?.updateConsent(personalized: personalized, consentTimestamp: consentTimestamp())
        }
    }

    private static func detectRegion() async -> AdRegion {
        let storefront = await Storefront.current?.countryCode
        let locale = Locale.current.region?.identifier
        return AdRegion.classify(storefrontAlpha3: storefront, localeAlpha2: locale)
    }

    private func consentTimestamp() -> Int {
        let stored = defaults.integer(forKey: Key.consentTime)
        return stored > 0 ? stored : Int(Date().timeIntervalSince1970)
    }

    // MARK: SDK-Start

    private static func makeProvider(for config: AdConfig) -> AdProvider? {
        switch config.provider {
        case .levelplay:
            #if canImport(IronSource)
            return LevelPlayProvider(appKey: config.appKey, bannerUnit: config.bannerUnit,
                                     interstitialUnit: config.interstitialUnit)
            #else
            return nil
            #endif
        case .startio:
            #if canImport(StartApp)
            return StartioProvider(appID: config.appKey)
            #else
            return nil
            #endif
        case .none:
            return nil
        }
    }

    /// SDK-Start genau einmal je Prozess, nur bei `.run` (also nach der iOS-Antwort und ggf. der
    /// eigenen Einwilligung).
    private func startIfAllowed() {
        guard case .run(let personalized) = decision, !sdkStartCalled, let config else { return }
        if provider == nil { provider = providerFactory(config) }
        guard let provider else { return }
        sdkStartCalled = true
        provider.start(personalized: personalized, consentTimestamp: consentTimestamp()) { [weak self] ok in
            self?.sdkDidInitialize(failed: !ok)
        }
    }

    private func sdkDidInitialize(failed: Bool) {
        if failed {
            sdkStartCalled = false // nächster Vordergrund versucht es erneut
            sdkReady = false
            return
        }
        sdkReady = decision.allowsSDK
        preloadInterstitial()
    }

    // MARK: Interstitial

    private func preloadInterstitial() {
        guard sdkReady, decision.allowsSDK, config?.hasInterstitial == true else { return }
        provider?.preloadInterstitial()
    }

    /// Nach „Parkplatz gesichert" / „Fahrt beendet" in der App. `blockingUI`: Paywall, Kauf,
    /// Einrichtungs-Check oder ein anderer Dialog ist sichtbar → nie.
    func interstitialMoment(_ placement: AdPlacement, blockingUI: Bool) {
        let now = Date()
        let last = defaults.object(forKey: Key.lastInterstitial) as? Date
        let loaded = provider?.interstitialReady ?? false
        guard AdGate.mayShowInterstitial(placement, decision: decision, sdkReady: sdkReady,
                                         adLoaded: loaded, blockingUI: blockingUI,
                                         lastShown: last, now: now),
              let provider else {
            preloadInterstitial()
            return
        }
        if provider.showInterstitial(from: AdPresenter.topViewController()) {
            defaults.set(now, forKey: Key.lastInterstitial)
        } else {
            preloadInterstitial()
        }
    }
}
