import AppTrackingTransparency
import Foundation
import StoreKit

/// Startargumente der UI-Tests für den Werbeplatz. Sie wirken nur zusammen mit `-uitest`.
enum ShowcaseLaunchArgs {
    /// Zeigt den Werbeplatz als Attrappe (ohne SDK), damit der UI-Test ihn finden kann.
    static let mock = "-uitestShowcaseMock"
    /// Simuliert einen Pro-Kunden für die Kaufprüfung des Werbeplatzes.
    static let owner = "-uitestProOwner"
}

extension ShowcaseCoordinator {
    /// Echte App: Einrichtung aus der Info.plist, LevelPlay nur wenn das SDK im Build ist,
    /// eigene Kaufprüfung über StoreKit 2, ATT über iOS.
    static func live(productIDs: [String]) -> ShowcaseCoordinator {
        let args = CommandLine.arguments
        let isUITest = args.contains("-uitest")
        let automated = isUITest
            || args.contains("-uiScreenshots")
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

        let backend: ShowcaseSDK?
        #if canImport(IronSource)
        backend = automated ? nil : LevelPlayShowcase()
        #else
        backend = nil
        #endif

        let defaults: UserDefaults
        if automated, let suite = UserDefaults(suiteName: "belegtresor.automation.showcase") {
            suite.removeObject(forKey: introDefaultsKey)
            defaults = suite
        } else {
            defaults = .standard
        }

        let simulatedOwner = isUITest && args.contains(ShowcaseLaunchArgs.owner)
        let ids = Set(productIDs)
        return ShowcaseCoordinator(
            keys: ShowcaseSetup(infoPlist: Bundle.main.infoDictionary),
            automated: automated,
            mock: isUITest && args.contains(ShowcaseLaunchArgs.mock),
            defaults: defaults,
            backend: backend,
            checkOwnership: {
                if automated { return simulatedOwner }
                return await Self.hasActiveEntitlement(productIDs: ids)
            },
            // Tests und Screenshot-Läufe fragen iOS nie; dort gilt „noch nicht gefragt“.
            readPermission: { automated ? .notAskedYet : Self.currentAdIDPermission() },
            // Kurz nach dem Aktivwerden kann iOS den Dialog still verwerfen; dann genau ein zweiter
            // Versuch eine Sekunde später. Bleibt es still, fragt der Coordinator beim nächsten Aktivwerden.
            requestTracking: {
                guard !automated else { return }
                for attempt in 0..<2 {
                    guard ATTrackingManager.trackingAuthorizationStatus == .notDetermined else { return }
                    if attempt > 0 { try? await Task.sleep(for: .seconds(1)) }
                    _ = await ATTrackingManager.requestTrackingAuthorization()
                }
            })
    }

    /// Echter iOS-Stand der App-Tracking-Transparenz.
    private static func currentAdIDPermission() -> VaultAdIDPermission {
        switch ATTrackingManager.trackingAuthorizationStatus {
        case .authorized: return .granted
        case .notDetermined: return .notAskedYet
        default: return .withheld
        }
    }

    /// Eigene Kaufprüfung: aktives, verifiziertes, nicht erstattetes Abo einer Pro-Produkt-ID.
    private static func hasActiveEntitlement(productIDs: Set<String>) async -> Bool {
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
