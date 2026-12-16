import AppTrackingTransparency
import Foundation
import StoreKit

/// Startargumente, unter denen nie ein Werbe-SDK läuft.
enum MarginLaunchFlags {
    static let uiTest = "-uitest"                  // ShelfUITests (wie StudioKit ReviewMoment)
    static let screenshots = "-uiScreenshots"      // Store-Screenshots
    static let showSlot = "-uitestMargin"         // UI-Test: Werbeplatz als Platzhalter zeigen
    static let ownsPro = "-uitestOwnsPro"          // UI-Test: so tun, als sei Shelf Pro gekauft

    static func isAutomation(arguments: [String] = CommandLine.arguments,
                             environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        arguments.contains(uiTest) || arguments.contains(screenshots)
            || environment["XCTestConfigurationFilePath"] != nil
    }
}

extension MarginDesk {
    /// Echte App: Einrichtung aus der Info.plist, LevelPlay nur wenn verlinkt und nie unter Automation.
    static func live() -> MarginDesk {
        let arguments = CommandLine.arguments
        let automation = MarginLaunchFlags.isAutomation(arguments: arguments)
        let network: MarginNetwork?
        #if canImport(IronSource)
        network = automation ? nil : MarginLevelPlayHook()
        #else
        network = nil
        #endif
        let store: UserDefaults
        if automation {
            store = UserDefaults(suiteName: "shelf.margin.automation") ?? .standard
            store.removeObject(forKey: flyleafKey)   // jeder Testlauf beginnt mit dem Vorsatzblatt
        } else {
            store = .standard
        }
        return MarginDesk(config: MarginConfig(infoDictionary: Bundle.main.infoDictionary),
                           automation: automation,
                           placeholder: automation && arguments.contains(MarginLaunchFlags.showSlot),
                           store: store,
                           network: network,
                           // Tests und Screenshot-Läufe lesen und fragen iOS nie.
                           readIDAccess: { automation ? .unanswered : MarginDesk.systemIDAccess() },
                           requestTracking: { if !automation { await MarginDesk.askTrackingPermission() } })
    }

    /// Prüft die Käufe selbst über StoreKit 2, bevor irgendetwas startet. Unter Automation
    /// entscheidet nur das Testflag (kein StoreKit im Testlauf).
    func verifyPurchasesAndOpen(productIDs: [String], knownPro: Bool) async {
        let owns: Bool
        if MarginLaunchFlags.isAutomation() {
            owns = knownPro || CommandLine.arguments.contains(MarginLaunchFlags.ownsPro)
        } else {
            let entitled = await Self.hasActiveEntitlement(productIDs: Set(productIDs))
            owns = knownPro || entitled
        }
        purchasesVerified(ownsPro: owns)
    }

    nonisolated static func hasActiveEntitlement(productIDs: Set<String>) async -> Bool {
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               productIDs.contains(transaction.productID),
               transaction.revocationDate == nil {
                return true
            }
        }
        return false
    }

    /// Stand der App-Tracking-Transparenz, so wie iOS ihn meldet.
    static func systemIDAccess() -> MarginIDAccess {
        switch ATTrackingManager.trackingAuthorizationStatus {
        case .authorized: return .shared
        case .notDetermined: return .unanswered
        default: return .notShared
        }
    }

    /// iOS-Dialog nach „Weiter“ am Vorsatzblatt, nur solange iOS noch nicht gefragt hat.
    /// Außerhalb des MainActors, damit Swift 6 den Rückruf von iOS nicht auf dem falschen Thread prüft.
    nonisolated static func askTrackingPermission() async {
        guard ATTrackingManager.trackingAuthorizationStatus == .notDetermined else { return }
        _ = await ATTrackingManager.requestTrackingAuthorization()
    }
}
