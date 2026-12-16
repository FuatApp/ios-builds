import AppTrackingTransparency
import Foundation
import Observation
import StoreKit

/// Brücke zum Werbe-SDK. Echte Umsetzung: `LedgerLevelPlayLink` (nur wenn LevelPlay im Build ist).
/// Bewusst schmal: Es gibt keinen Weg, App-Daten an das SDK zu reichen.
@MainActor
protocol AdSDKBridge: AnyObject {
    /// Initialisiert das SDK einmalig. `true` = bereit für Banner.
    func boot(appKey: String, personalized: Bool) async -> Bool
    /// Die iOS-Freigabe der Werbe-ID hat sich geändert (z. B. in den iOS-Einstellungen).
    func applyPersonalization(_ personalized: Bool)
}

/// Zustand des einen Werbeplatzes in SideLedger.
///
/// Reihenfolge beim Start:
///  1. `verifyPurchases()` prüft per StoreKit alle aktiven Käufe (Abo, Lifetime, Restore).
///  2. Erst danach entscheidet `AdPolicy`, ob ein Werbeplatz erscheint.
///  3. Vor dem ersten SDK-Start steht dort ein Hinweis mit genau einem Knopf („Weiter“).
///  4. Danach fragt iOS per App-Tracking-Transparenz, sofern iOS noch nicht gefragt hat.
///     Zugeschnittene Anzeigen nur bei Freigabe durch iOS, sonst allgemeine.
///  5. Käufer: Platz verschwindet sofort; beim nächsten Start wird das SDK nie initialisiert.
@MainActor
@Observable
final class BannerSlotModel {
    enum Slot: Equatable {
        /// Nichts zu sehen (Vollversion, keine Einrichtung, Test, Käufe ungeprüft, SDK-Fehler).
        case off
        /// Hinweis mit „Weiter“ am Werbeplatz.
        case adPrimer
        /// SDK startet, noch kein Banner.
        case preparing
        /// Banner der angegebenen Unit laden.
        case live(bannerUnit: String)
        /// UI-Test-Attrappe ohne SDK.
        case stub
    }

    private enum SDKPhase { case idle, booting, ready, failed }

    static let primerDefaultsKey = "ledger.adPrimerDone"

    private(set) var slot: Slot = .off
    private(set) var primerDone: Bool
    private(set) var adIDStatus: LedgerAdIDStatus

    let config: AdNetworkConfig?
    let context: AdLaunchContext
    private let defaults: UserDefaults
    private let sdk: AdSDKBridge?
    private let activeProductIDs: @MainActor () async -> [String]
    private let readAdIDStatus: @MainActor () -> LedgerAdIDStatus
    private let requestTracking: @MainActor () async -> Void

    private var purchasesVerified = false
    private var ownsFullVersion = false
    private var sdkPhase: SDKPhase = .idle

    init(config: AdNetworkConfig?,
         context: AdLaunchContext,
         defaults: UserDefaults,
         sdk: AdSDKBridge?,
         activeProductIDs: @escaping @MainActor () async -> [String],
         readAdIDStatus: @escaping @MainActor () -> LedgerAdIDStatus,
         requestTracking: @escaping @MainActor () async -> Void) {
        self.config = config
        self.context = context
        self.defaults = defaults
        self.sdk = sdk
        self.activeProductIDs = activeProductIDs
        self.readAdIDStatus = readAdIDStatus
        self.requestTracking = requestTracking
        primerDone = defaults.bool(forKey: Self.primerDefaultsKey)
        adIDStatus = readAdIDStatus()
    }

    /// Produktiv-Instanz: Info.plist, StoreKit 2, LevelPlay (falls verlinkt), ATT.
    static func live() -> BannerSlotModel {
        let info = ProcessInfo.processInfo
        let context = AdLaunchContext(arguments: info.arguments, environment: info.environment)
        var defaults = UserDefaults.standard
        if context.isAutomated, let isolated = UserDefaults(suiteName: "sideledger.ads.automation") {
            // Tests starten immer ohne gespeicherten Hinweis und berühren nie die echten Einstellungen.
            isolated.removeObject(forKey: primerDefaultsKey)
            defaults = isolated
        }
        var bridge: AdSDKBridge?
        #if canImport(IronSource)
        if !context.isAutomated { bridge = LedgerLevelPlayLink() }
        #endif
        let automated = context.isAutomated
        return BannerSlotModel(
            config: AdNetworkConfig(infoDictionary: Bundle.main.infoDictionary),
            context: context,
            defaults: defaults,
            sdk: bridge,
            activeProductIDs: Self.storeKitActiveProductIDs,
            // Tests und Screenshot-Läufe fragen iOS nie; dort gilt „noch nicht gefragt“.
            readAdIDStatus: { automated ? .pendingSystemAsk : Self.systemAdIDStatus() },
            requestTracking: {
                guard !automated, ATTrackingManager.trackingAuthorizationStatus == .notDetermined else { return }
                _ = await ATTrackingManager.requestTrackingAuthorization()
            })
    }

    /// Echter iOS-Stand der App-Tracking-Transparenz.
    private static func systemAdIDStatus() -> LedgerAdIDStatus {
        switch ATTrackingManager.trackingAuthorizationStatus {
        case .authorized: return .shared
        case .notDetermined: return .pendingSystemAsk
        default: return .notShared
        }
    }

    /// Alle aktiven, verifizierten und nicht widerrufenen Käufe dieses Apple-Kontos.
    private static func storeKitActiveProductIDs() async -> [String] {
        var ids: [String] = []
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.revocationDate == nil {
                ids.append(transaction.productID)
            }
        }
        return ids
    }

    /// Werbe-Abschnitt in den Einstellungen anbieten? Nur, wo auch ein Werbeplatz erscheinen darf.
    var adSettingsVisible: Bool {
        AdPolicy.slotAllowed(purchasesVerified: purchasesVerified, ownsFullVersion: ownsFullVersion,
                             context: context, configured: config != nil && (sdk != nil || context.showsStub))
    }

    // MARK: Ablauf

    /// Einmal nach dem Onboarding aufrufen. Vorher bleibt der Platz leer und das SDK aus.
    func verifyPurchases() async {
        let owned = AdPolicy.ownsFullVersion(activeProductIDs: await activeProductIDs())
        purchasesVerified = true
        ownsFullVersion = owned || context.simulatesOwner
        reevaluate()
    }

    /// Bei jeder Änderung des Pro-Status (Kauf, Wiederherstellen, Ablauf).
    func proStatusChanged(isPro: Bool) async {
        if isPro {
            ownsFullVersion = true
            reevaluate()
            return
        }
        guard purchasesVerified else { return }
        await verifyPurchases()
    }

    /// Einziger Knopf des Hinweises am Werbeplatz. Danach fragt iOS selbst, falls noch offen.
    /// Die App bietet keinen Weg, den iOS-Dialog zu überspringen.
    func primerConfirmed() async {
        guard adSettingsVisible else { return }
        primerDone = true
        defaults.set(true, forKey: Self.primerDefaultsKey)
        if AdPolicy.systemAskDue(adIDStatus, automated: context.isAutomated, owner: ownsFullVersion) {
            await requestTracking()
        }
        syncAdIDStatus()
        reevaluate()
    }

    /// App wieder im Vordergrund: Die Freigabe kann in den iOS-Einstellungen geändert worden sein.
    func syncAdIDStatus() {
        let current = readAdIDStatus()
        guard current != adIDStatus else { return }
        adIDStatus = current
        if sdkPhase == .ready {
            sdk?.applyPersonalization(AdPolicy.tailoredAdsAllowed(current))
        }
    }

    private func reevaluate() {
        guard adSettingsVisible, let config = config ?? stubConfig else {
            slot = .off
            return
        }
        guard primerDone else {
            slot = .adPrimer
            return
        }
        if context.showsStub {
            slot = .stub
            return
        }
        switch sdkPhase {
        case .ready:
            slot = .live(bannerUnit: config.bannerUnit)
        case .failed:
            slot = .off
        case .booting:
            slot = .preparing
        case .idle:
            slot = .preparing
            bootSDK(config)
        }
    }

    /// Im UI-Test darf die Attrappe auch ohne echte Einrichtung erscheinen.
    private var stubConfig: AdNetworkConfig? {
        context.showsStub ? AdNetworkConfig(network: AdNetworkConfig.supportedNetwork, appKey: "stub", bannerUnit: "stub") : nil
    }

    private func bootSDK(_ config: AdNetworkConfig) {
        guard AdPolicy.sdkMayStart(purchasesVerified: purchasesVerified, ownsFullVersion: ownsFullVersion,
                                   context: context, configured: self.config != nil,
                                   primerDone: primerDone),
              let sdk else { return }
        sdkPhase = .booting
        let personalized = AdPolicy.tailoredAdsAllowed(adIDStatus)
        Task { [weak self] in
            let ok = await sdk.boot(appKey: config.appKey, personalized: personalized)
            guard let self else { return }
            self.sdkPhase = ok ? .ready : .failed
            // Freigabe kann sich während des Starts geändert haben: dem SDK den aktuellen Stand geben.
            let now = AdPolicy.tailoredAdsAllowed(self.adIDStatus)
            if ok, now != personalized { sdk.applyPersonalization(now) }
            self.reevaluate()
        }
    }
}
