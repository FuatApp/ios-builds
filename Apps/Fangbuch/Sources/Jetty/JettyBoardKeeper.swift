import Foundation
import Observation
import StoreKit
#if canImport(AppTrackingTransparency)
import AppTrackingTransparency
#endif

/// Verbindung zum Werbe-SDK. Bewusst nur appKey + Einwilligung: Fang-, Gewässer- oder
/// Standortdaten können über diese Schnittstelle gar nicht ans SDK gelangen.
@MainActor
protocol JettyAdSource: AnyObject {
    /// Initialisiert das SDK einmalig. `true` = bereit für Banner.
    func boot(appKey: String, personal: Bool) async -> Bool
    /// Einwilligung nachträglich ändern (Schalter in den Einstellungen).
    func applyConsent(personal: Bool)
}

/// Steuert den Werbeplatz der Gratisversion.
///
/// Reihenfolge, die nie umgangen wird:
///  1. `purchasesVerified(isPro:)` — erst wenn StoreKit geantwortet hat, gibt es überhaupt einen Platz.
///  2. Gratisnutzer sieht die Frage am Werbeplatz; erst die Antwort erlaubt den SDK-Start.
///  3. ATT nur nach „Ja".
/// Pro (auch nach Wiederherstellen) räumt den Platz sofort; beim nächsten Start bootet nichts.
@MainActor
@Observable
final class JettyBoardKeeper {
    enum Slot: Equatable {
        /// Nichts anzeigen (Pro, keine Einrichtung, Automation, Käufe ungeprüft, SDK-Fehler).
        case none
        /// Die Einwilligungsfrage steht dort, wo später das Banner sitzt.
        case question
        /// SDK bootet; Platz wird freigehalten.
        case pending
        /// Banner für diese Unit laden.
        case live(unitID: String)
        /// UI-Test-Attrappe ohne SDK.
        case dummy
    }

    private enum BootState { case idle, running, ready, failed }

    static let consentKey = "fangbuch.jetty.consent"

    private(set) var slot: Slot = .none
    private(set) var consent: JettyConsent?

    let config: JettyBoardSetup?
    private let automated: Bool
    private let dummy: Bool
    private let forcedPro: Bool
    private let store: UserDefaults
    private let feed: JettyAdSource?
    private let requestTracking: @MainActor () async -> Void

    private var verified = false
    private var isPro = false
    @ObservationIgnored private var bootState: BootState = .idle

    init(config: JettyBoardSetup?,
         automated: Bool,
         dummy: Bool = false,
         forcedPro: Bool = false,
         store: UserDefaults,
         feed: JettyAdSource?,
         requestTracking: @escaping @MainActor () async -> Void) {
        self.config = config
        self.automated = automated
        self.dummy = dummy
        self.forcedPro = forcedPro
        self.store = store
        self.feed = feed
        self.requestTracking = requestTracking
        self.consent = store.string(forKey: Self.consentKey).flatMap(JettyConsent.init(rawValue:))
    }

    /// Echte App: Einrichtung aus der Info.plist, LevelPlay nur, wenn das Paket gelinkt ist
    /// und keine Automation läuft.
    static func live(arguments: [String] = ProcessInfo.processInfo.arguments,
                     environment: [String: String] = ProcessInfo.processInfo.environment) -> JettyBoardKeeper {
        let automated = JettyBoardRules.isAutomated(arguments: arguments, environment: environment)
        var feed: JettyAdSource?
        #if canImport(IronSource)
        if !automated { feed = LevelPlayJettySource() }
        #endif
        var store = UserDefaults.standard
        if automated, let volatile = UserDefaults(suiteName: "fangbuch.jetty.automation") {
            volatile.removeObject(forKey: consentKey)
            store = volatile
        }
        return JettyBoardKeeper(config: JettyBoardSetup(infoPlist: Bundle.main.infoDictionary),
                           automated: automated,
                           dummy: JettyBoardRules.wantsDummy(arguments: arguments),
                           forcedPro: JettyBoardRules.forcesPro(arguments: arguments),
                           store: store,
                           feed: feed,
                           requestTracking: JettyBoardKeeper.systemTrackingPrompt)
    }

    private static func systemTrackingPrompt() async {
        #if canImport(AppTrackingTransparency)
        guard ATTrackingManager.trackingAuthorizationStatus == .notDetermined else { return }
        _ = await ATTrackingManager.requestTrackingAuthorization()
        #endif
    }

    /// Ob die Einstellungen den Schalter „Personalisierte Werbung" zeigen.
    var offersConsentSetting: Bool {
        verified && JettyBoardRules.reservesSlot(isPro: isPro, automated: automated,
                                               canServe: config != nil && feed != nil, dummy: dummy)
    }

    // MARK: Ereignisse

    /// Einmal nach der Kaufprüfung beim Start.
    func purchasesVerified(isPro: Bool) async {
        verified = true
        self.isPro = isPro || forcedPro
        await settle()
    }

    /// Kauf, Wiederherstellen oder Widerruf während der Laufzeit.
    func proStatusChanged(_ isPro: Bool) async {
        self.isPro = isPro || forcedPro
        await settle()
    }

    /// Antwort am Werbeplatz oder Schalter in den Einstellungen.
    func answer(_ newConsent: JettyConsent) async {
        consent = newConsent
        store.set(newConsent.rawValue, forKey: Self.consentKey)
        if JettyBoardRules.mayAskTracking(consent: newConsent, automated: automated || dummy, isPro: isPro) {
            await requestTracking()
        }
        if bootState == .ready { feed?.applyConsent(personal: newConsent == .personal) }
        await settle()
    }

    // MARK: Zustand

    private func settle() async {
        guard offersConsentSetting else {
            slot = .none
            return
        }
        guard let consent else {
            slot = .question
            return
        }
        if dummy {
            slot = .dummy
            return
        }
        switch bootState {
        case .ready:
            if let config { slot = .live(unitID: config.unitID) }
        case .failed:
            slot = .none
        case .running:
            slot = .pending
        case .idle:
            guard JettyBoardRules.mayBootSDK(purchasesVerified: verified, isPro: isPro, automated: automated,
                                           config: config, consent: consent),
                  let config, let feed else {
                slot = .none
                return
            }
            bootState = .running
            slot = .pending
            let ok = await feed.boot(appKey: config.appKey, personal: consent == .personal)
            bootState = ok ? .ready : .failed
            await settle()
        }
    }
}

/// Eigene Kaufprüfung vor dem Werbestart: fragt StoreKit direkt, statt auf den ersten
/// `SubscriptionManager.refresh()` zu warten. Ein Käufer gilt damit nie kurz als Gratisnutzer.
enum CatchLogPurchaseCheck {
    static func holdsPro(productIDs: [String]) async -> Bool {
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               productIDs.contains(transaction.productID),
               transaction.revocationDate == nil {
                return true
            }
        }
        return false
    }
}
