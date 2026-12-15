import Foundation
import Observation

/// Verbindung zum Werbe-SDK. Echte Umsetzung: `LevelPlayShowcase` (nur im Release-Build mit SDK).
/// Unit-Tests setzen eine Attrappe ein. Die Schnittstelle kennt bewusst keine App-Daten.
@MainActor
protocol ShowcaseSDK: AnyObject, Sendable {
    /// Startet das SDK. `true`, wenn es bereit ist.
    func boot(appKey: String, personalised: Bool) async -> Bool
    /// Die iOS-Freigabe der Werbe-ID hat sich geändert (z. B. in den iOS-Einstellungen).
    func applyPrivacy(personalised: Bool)
}

/// Ablauf des einen Werbeplatzes:
///  1. Nichts, bis die eigene Kaufprüfung durch ist (`ownershipChecked`).
///  2. Gratisnutzer sehen am Werbeplatz eine Erklärung mit genau einem Knopf („Weiter“).
///  3. Danach fragt iOS per App-Tracking-Transparenz, sofern iOS noch nicht gefragt hat.
///     Personalisierte Werbung nur bei Freigabe durch iOS.
///  4. Erst dann startet das SDK, danach das Banner.
///  5. Kauf oder Wiederherstellen lässt den Platz sofort verschwinden. Beim nächsten Start sieht
///     die Kaufprüfung den Kauf, und das SDK wird gar nicht mehr gestartet.
@MainActor
@Observable
final class ShowcaseCoordinator {
    enum Stage: Equatable {
        /// Kein Werbeplatz (Pro, keine Einrichtung, Automation, Kaufprüfung läuft noch, SDK-Fehler).
        case off
        /// Erklärung mit „Weiter“ steht am Werbeplatz.
        case intro
        /// SDK startet; der Platz bleibt leer.
        case starting
        /// Banner darf geladen werden.
        case live(bannerID: String)
        /// UI-Test: sichtbarer Platz ohne SDK.
        case mock
    }

    static let introDefaultsKey = "vault.showcase.introDone"

    private(set) var stage: Stage = .off
    private(set) var introDone: Bool
    private(set) var permission: VaultAdIDPermission

    let keys: ShowcaseSetup?
    private let automated: Bool
    private let mock: Bool
    private let defaults: UserDefaults
    private let backend: ShowcaseSDK?
    private let checkOwnership: @MainActor () async -> Bool
    private let readPermission: @MainActor () -> VaultAdIDPermission
    private let requestTracking: @MainActor () async -> Void

    private var ownershipKnown = false
    private var owner = false
    private var latestStoreSignal: Bool?
    private var booting = false
    private var sdkReady = false
    private var sdkBroken = false
    /// Laufender SDK-Start (Tests warten darauf).
    private(set) var bootTask: Task<Void, Never>?

    init(keys: ShowcaseSetup?,
         automated: Bool,
         mock: Bool,
         defaults: UserDefaults,
         backend: ShowcaseSDK?,
         checkOwnership: @escaping @MainActor () async -> Bool,
         readPermission: @escaping @MainActor () -> VaultAdIDPermission,
         requestTracking: @escaping @MainActor () async -> Void) {
        self.keys = keys
        self.automated = automated
        self.mock = mock
        self.defaults = defaults
        self.backend = backend
        self.checkOwnership = checkOwnership
        self.readPermission = readPermission
        self.requestTracking = requestTracking
        self.introDone = defaults.bool(forKey: Self.introDefaultsKey)
        self.permission = readPermission()
    }

    /// Ob Werbeplatz und Werbe-Einstellungen überhaupt in Frage kommen.
    var offersControls: Bool {
        ShowcaseRules.showsSlot(ownershipKnown: ownershipKnown, owner: owner, automated: automated,
                                configured: keys != nil && backend != nil, mock: mock)
    }

    // MARK: Eingänge

    /// Einmal nach dem Onboarding aufrufen (RootTabView). Prüft die Käufe selbst über StoreKit,
    /// unabhängig davon, wann StudioKit seinen Status lädt.
    func ownershipChecked() async {
        let found = await checkOwnership()
        // Hat StudioKit inzwischen einen Kauf gemeldet, gilt der auch (Kauf während der Prüfung).
        owner = found || (latestStoreSignal ?? false)
        ownershipKnown = true
        recompute()
    }

    /// Jede Änderung von `SubscriptionManager.isPro` (Kauf, Wiederherstellen, Ablauf, Erstattung).
    func storeSignal(isPro: Bool) {
        latestStoreSignal = isPro
        guard ownershipKnown else { return }
        owner = isPro
        recompute()
    }

    /// Einziger Knopf der Erklärung am Werbeplatz. Danach fragt iOS selbst, falls noch offen.
    /// Es gibt keinen Weg, den iOS-Dialog über die App zu überspringen.
    func introAccepted() async {
        guard offersControls else { return }
        introDone = true
        defaults.set(true, forKey: Self.introDefaultsKey)
        if ShowcaseRules.needsSystemPrompt(permission, automated: automated, owner: owner) {
            await requestTracking()
        }
        resyncPermission()
        recompute()
    }

    /// App wieder im Vordergrund: Die Freigabe kann in den iOS-Einstellungen geändert worden sein.
    func resyncPermission() {
        let now = readPermission()
        guard now != permission else { return }
        permission = now
        if sdkReady { backend?.applyPrivacy(personalised: ShowcaseRules.allowsPersonalisedAds(now)) }
    }

    // MARK: Zustand

    private func recompute() {
        guard offersControls else {
            stage = .off
            return
        }
        guard introDone else {
            stage = .intro
            return
        }
        if automated {
            stage = mock ? .mock : .off
            return
        }
        if sdkReady, let keys {
            stage = .live(bannerID: keys.bannerID)
            return
        }
        if sdkBroken {
            // Ein Fehlstart wird in dieser Sitzung nicht wiederholt (keine Schleife, kein leerer Platz).
            stage = .off
            return
        }
        stage = .starting
        bootIfAllowed()
    }

    private func bootIfAllowed() {
        guard ShowcaseRules.mayBootSDK(ownershipKnown: ownershipKnown, owner: owner, automated: automated,
                                       keys: keys, introDone: introDone),
              !booting, !sdkReady, !sdkBroken, let keys, let backend else { return }
        booting = true
        let personalised = ShowcaseRules.allowsPersonalisedAds(permission)
        bootTask = Task { [weak self] in
            let ready = await backend.boot(appKey: keys.appKey, personalised: personalised)
            guard let self else { return }
            self.booting = false
            self.sdkReady = ready
            self.sdkBroken = !ready
            // Freigabe kann sich während des Starts geändert haben: dem SDK den aktuellen Stand geben.
            if ready, ShowcaseRules.allowsPersonalisedAds(self.permission) != personalised {
                backend.applyPrivacy(personalised: ShowcaseRules.allowsPersonalisedAds(self.permission))
            }
            self.recompute()
        }
    }
}
