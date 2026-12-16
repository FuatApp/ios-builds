import Foundation
import Observation

/// Verbindung zum Werbe-SDK. Echt: `MarginLevelPlayHook` (nur wenn das SDK verlinkt ist).
/// Unit-Tests setzen eine Attrappe ein.
@MainActor
protocol MarginNetwork: AnyObject {
    func launch(appKey: String, personalized: Bool, completion: @escaping @MainActor @Sendable (Bool) -> Void)
    func applyPersonalization(_ personalized: Bool)
}

/// Verwaltet den Werbeplatz von Shelf. Reihenfolge, die nie umgangen wird:
///  1. Kaufstatus prüfen (`purchasesVerified`). Vorher gibt es keinen Platz.
///  2. Am Werbeplatz steht das Vorsatzblatt: kurze Erklärung, genau ein Knopf „Weiter“.
///  3. Danach fragt iOS per App-Tracking-Transparenz, sofern iOS noch nicht gefragt hat.
///     Passende Anzeigen nur bei Freigabe durch iOS, sonst allgemeine.
///  4. Erst dann startet das SDK, und nur, wenn `MarginPolicy` zustimmt.
/// Nach Kauf oder Wiederherstellen verschwindet der Platz sofort. Beim nächsten Start
/// ergibt die Kaufprüfung `.owner`, und das SDK wird gar nicht erst initialisiert.
@MainActor
@Observable
final class MarginDesk {
    static let flyleafKey = "shelf.margin.flyleafTurned"

    /// Was gerade an den Werbeplatz gehört (von `MarginStrip` gelesen).
    private(set) var decision: MarginPolicy.Decision = .noSlot
    private(set) var flyleafTurned: Bool
    /// Echter iOS-Stand der Werbe-ID-Freigabe (für die Einstellungen und das SDK).
    private(set) var idAccess: MarginIDAccess

    let config: MarginConfig?

    @ObservationIgnored private let automation: Bool
    @ObservationIgnored private let placeholder: Bool
    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private let network: MarginNetwork?
    @ObservationIgnored private let readIDAccess: @MainActor () -> MarginIDAccess
    @ObservationIgnored private let requestTracking: @MainActor () async -> Void
    @ObservationIgnored private var ownership: ProOwnership = .unchecked
    @ObservationIgnored private var sdk: MarginSDKState = .idle

    init(config: MarginConfig?,
         automation: Bool,
         placeholder: Bool,
         store: UserDefaults,
         network: MarginNetwork?,
         readIDAccess: @escaping @MainActor () -> MarginIDAccess,
         requestTracking: @escaping @MainActor () async -> Void) {
        self.config = config
        self.automation = automation
        self.placeholder = placeholder
        self.store = store
        self.network = network
        self.readIDAccess = readIDAccess
        self.requestTracking = requestTracking
        self.flyleafTurned = store.bool(forKey: Self.flyleafKey)
        self.idAccess = readIDAccess()
    }

    private var situation: MarginPolicy.Situation {
        .init(ownership: ownership, automation: automation, placeholder: placeholder,
              configured: config != nil, sdkLinked: network != nil, flyleafTurned: flyleafTurned, sdk: sdk)
    }

    /// Ob unter Einstellungen der Abschnitt „Werbung“ erscheint.
    var offersSettings: Bool { MarginPolicy.offersSettings(situation) }

    /// Banner-Unit, sobald das Banner geladen werden darf.
    var liveBannerUnit: String? {
        decision == .showBanner ? config?.bannerUnit : nil
    }

    // MARK: Kaufstatus

    /// Einmal pro Start, NACHDEM die Käufe geprüft sind.
    func purchasesVerified(ownsPro: Bool) {
        ownership = ownsPro ? .owner : .free
        reconcile()
    }

    /// Bei jeder Änderung des Pro-Status (Kauf, Wiederherstellen, Ablauf).
    /// Ein „Pro“ gilt sofort; ein „kein Pro“ erst, wenn die Prüfung beim Start gelaufen ist.
    func proStatusChanged(ownsPro: Bool) {
        if ownsPro {
            ownership = .owner
        } else if ownership != .unchecked {
            ownership = .free
        }
        reconcile()
    }

    // MARK: Vorsatzblatt und iOS-Freigabe

    /// Einziger Knopf am Werbeplatz („Weiter“). Danach fragt iOS selbst, falls noch offen.
    /// Es gibt in Shelf keine Antwort, mit der sich der iOS-Dialog überspringen ließe.
    func turnFlyleaf() async {
        guard ownership == .free, offersSettings else { return }
        flyleafTurned = true
        store.set(true, forKey: Self.flyleafKey)
        if MarginPolicy.wantsSystemAsk(idAccess, automation: automation, ownership: ownership) {
            await requestTracking()
        }
        syncIDAccess()
        reconcile()
    }

    /// App kommt zurück in den Vordergrund: Die Freigabe kann in den iOS-Einstellungen geändert
    /// worden sein. Ein laufendes SDK bekommt den neuen Stand ohne Neustart.
    func syncIDAccess() {
        let current = readIDAccess()
        guard current != idAccess else { return }
        idAccess = current
        if sdk == .running {
            network?.applyPersonalization(MarginPolicy.tailored(current))
        }
    }

    // MARK: Ablauf

    private func reconcile() {
        let next = MarginPolicy.decide(situation)
        guard next == .launchSDK else {
            decision = next
            return
        }
        launchSDK()
    }

    private func launchSDK() {
        guard let config, let network else {
            decision = .noSlot
            return
        }
        sdk = .launching
        decision = .waitForSDK
        let personalized = MarginPolicy.tailored(idAccess)
        network.launch(appKey: config.appKey, personalized: personalized) { [weak self] ok in
            guard let self else { return }
            self.sdk = ok ? .running : .failed
            // Die Freigabe kann sich während des Starts geändert haben: aktuellen Stand nachreichen.
            if ok, MarginPolicy.tailored(self.idAccess) != personalized {
                self.network?.applyPersonalization(MarginPolicy.tailored(self.idAccess))
            }
            self.reconcile()
        }
    }
}
