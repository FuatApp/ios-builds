import Foundation
import Observation
import StoreKit
#if canImport(AppTrackingTransparency)
import AppTrackingTransparency
#endif

/// Verbindung zum Werbe-SDK. Bewusst nur appKey + „passende Werbung ja/nein“: Fang-, Gewässer-
/// oder Standortdaten können über diese Schnittstelle gar nicht ans SDK gelangen.
@MainActor
protocol JettyAdSource: AnyObject {
    /// Initialisiert das SDK einmalig. `true` = bereit für Banner.
    func start(key: String, matched: Bool) async -> Bool
    /// iOS-Entscheidung hat sich geändert (z. B. in den iOS-Einstellungen).
    func updateSignals(matched: Bool)
}

/// Steuert den Werbeplatz der Gratisversion.
///
/// Reihenfolge, die nie umgangen wird:
///  1. `purchasesVerified(isPro:)` — erst wenn StoreKit geantwortet hat, gibt es überhaupt einen Platz.
///  2. Gratisnutzer sieht am Werbeplatz einen Hinweis mit nur einem Knopf „Weiter“.
///  3. Danach fragt iOS (ATT), sofern noch offen. Passende Werbung nur bei „erlaubt“.
///  4. Erst dann startet das SDK.
/// Pro (auch nach Wiederherstellen) räumt den Platz sofort; beim nächsten Start bootet nichts.
@MainActor
@Observable
final class JettyBoardKeeper {
    enum Slot: Equatable {
        /// Nichts anzeigen (Pro, keine Einrichtung, Automation, Käufe ungeprüft, SDK-Fehler).
        case none
        /// Hinweis mit „Weiter“ dort, wo später das Banner sitzt.
        case notice
        /// SDK bootet; Platz wird freigehalten.
        case pending
        /// Banner für diese Unit laden.
        case live(unitID: String)
        /// UI-Test-Attrappe ohne SDK.
        case dummy
    }

    private enum NetState { case asleep, waking, awake, broken }

    static let noticeKey = "fangbuch.jetty.noticeSeen"

    private(set) var slot: Slot = .none
    private(set) var noticeSeen: Bool
    private(set) var tracking: JettyTrackingAnswer

    let config: JettyBoardSetup?
    private let automated: Bool
    private let dummy: Bool
    private let forcedPro: Bool
    private let store: UserDefaults
    private let feed: JettyAdSource?
    private let readTracking: @MainActor () -> JettyTrackingAnswer
    private let requestTracking: @MainActor () async -> Void

    private var verified = false
    private var isPro = false
    @ObservationIgnored private var net: NetState = .asleep

    init(config: JettyBoardSetup?,
         automated: Bool,
         dummy: Bool = false,
         forcedPro: Bool = false,
         store: UserDefaults,
         feed: JettyAdSource?,
         readTracking: @escaping @MainActor () -> JettyTrackingAnswer,
         requestTracking: @escaping @MainActor () async -> Void) {
        self.config = config
        self.automated = automated
        self.dummy = dummy
        self.forcedPro = forcedPro
        self.store = store
        self.feed = feed
        self.readTracking = readTracking
        self.requestTracking = requestTracking
        self.noticeSeen = store.bool(forKey: Self.noticeKey)
        self.tracking = readTracking()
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
            volatile.removeObject(forKey: noticeKey)
            store = volatile
        }
        // Tests und Screenshot-Läufe fragen iOS nie; dort gilt „noch nicht gefragt“.
        let reader: @MainActor () -> JettyTrackingAnswer = automated
            ? { JettyTrackingAnswer.open }
            : { JettyBoardKeeper.systemTrackingAnswer() }
        return JettyBoardKeeper(config: JettyBoardSetup(infoPlist: Bundle.main.infoDictionary),
                                automated: automated,
                                dummy: JettyBoardRules.wantsDummy(arguments: arguments),
                                forcedPro: JettyBoardRules.forcesPro(arguments: arguments),
                                store: store,
                                feed: feed,
                                readTracking: reader,
                                requestTracking: JettyBoardKeeper.systemTrackingPrompt)
    }

    private static func systemTrackingAnswer() -> JettyTrackingAnswer {
        #if canImport(AppTrackingTransparency)
        switch ATTrackingManager.trackingAuthorizationStatus {
        case .authorized: return .allowed
        case .notDetermined: return .open
        default: return .declined
        }
        #else
        return .declined
        #endif
    }

    private static func systemTrackingPrompt() async {
        #if canImport(AppTrackingTransparency)
        guard ATTrackingManager.trackingAuthorizationStatus == .notDetermined else { return }
        _ = await ATTrackingManager.requestTrackingAuthorization()
        #endif
    }

    /// Ob die Einstellungen den Abschnitt „Werbung in der Gratisversion“ zeigen.
    var offersAdSettings: Bool {
        verified && JettyBoardRules.holdsSlot(paid: isPro, underTest: automated,
                                              servable: config != nil && feed != nil, dummy: dummy)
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

    /// Einziger Knopf am Hinweis. Danach fragt iOS selbst, sofern es noch nicht gefragt hat.
    func continueFromNotice() async {
        guard offersAdSettings else { return }
        noticeSeen = true
        store.set(true, forKey: Self.noticeKey)
        if JettyBoardRules.showsSystemDialog(for: tracking, underTest: automated || dummy, paid: isPro) {
            await requestTracking()
        }
        reloadTracking()
        await settle()
    }

    /// App wieder im Vordergrund: Die Entscheidung kann in den iOS-Einstellungen geändert worden sein.
    func appBecameActive() {
        reloadTracking()
    }

    private func reloadTracking() {
        let now = readTracking()
        guard now != tracking else { return }
        tracking = now
        if net == .awake { feed?.updateSignals(matched: JettyBoardRules.matchedAds(now)) }
    }

    // MARK: Zustand

    private func settle() async {
        guard offersAdSettings else {
            slot = .none
            return
        }
        guard noticeSeen else {
            slot = .notice
            return
        }
        if dummy {
            slot = .dummy
            return
        }
        switch net {
        case .awake:
            if let config { slot = .live(unitID: config.unitID) }
        case .broken:
            slot = .none
        case .waking:
            slot = .pending
        case .asleep:
            guard JettyBoardRules.canWakeNetwork(storeChecked: verified, paid: isPro, underTest: automated,
                                                 setup: config, noticeSeen: noticeSeen),
                  let config, let feed else {
                slot = .none
                return
            }
            net = .waking
            slot = .pending
            let ok = await feed.start(key: config.appKey, matched: JettyBoardRules.matchedAds(tracking))
            net = ok ? .awake : .broken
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
