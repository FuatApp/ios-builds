import Foundation
import KrempelCore

/// Startschalter aus den Launch-Argumenten. Nur UI-Tests und Screenshots setzen sie; ein vorbereiteter
/// Spielstand (`-krempelScene`) wird nur in der Automation geladen.
///  - `-krempelUITest`        leerer Spielstand in einem Temp-Ordner, keine Töne, kein Werbe-SDK
///  - `-krempelScreenshots`   wie UITest, für Store-Screenshots
///  - `-krempelSeed <n>`      fester Seed für neue Läufe (deterministisch)
///  - `-krempelScene <name>`  vorbereiteter Stand: chain, crate, stall, merchants, book, paywall, unlock
///  - `-krempelProPreview`    spielt Pro (ohne Kauf)
///  - `-krempelBillMock`      Probe-Aushang statt SDK (Marktschreier, Sources/Crier)
///  - `-krempelOpenURL <url>` öffnet beim Start einen Herausforderungs-Link (wie `onOpenURL`)
struct LaunchSwitches: Equatable {
    let automated: Bool
    let screenshots: Bool
    let proPreview: Bool
    let seed: UInt64?
    let scene: String?
    let openURL: String?

    init(arguments: [String], environment: [String: String]) {
        let ui = arguments.contains("-krempelUITest")
        let shots = arguments.contains("-krempelScreenshots")
        automated = ui || shots
        screenshots = shots
        proPreview = automated && arguments.contains("-krempelProPreview")
        seed = Self.value(after: "-krempelSeed", in: arguments).flatMap { UInt64($0) }
        scene = automated ? Self.value(after: "-krempelScene", in: arguments) : nil
        openURL = automated ? Self.value(after: "-krempelOpenURL", in: arguments) : nil
    }

    static let current = LaunchSwitches(arguments: ProcessInfo.processInfo.arguments,
                                        environment: ProcessInfo.processInfo.environment)

    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
        return arguments[i + 1]
    }
}

/// Was Gratis und Pro dürfen (reine Regeln, Tests/AppUnlockTests.swift).
enum UnlockRules {
    /// Gratis: nur freie Händler (Hilde). Pro: alle.
    static func merchantOpen(_ merchant: MerchantDef, pro: Bool) -> Bool { pro || merchant.free }

    /// Tageslauf nur mit Pro.
    static func dailyOpen(pro: Bool) -> Bool { pro }

    /// Schwierigkeitsstufen: Gratis nur 1, Pro bis zur freigespielten Stufe (1…10).
    static func difficulties(pro: Bool, unlocked: Int) -> ClosedRange<Int> {
        pro ? 1 ... min(max(unlocked, 1), 10) : 1 ... 1
    }

    /// Freischalt-Karte am Laufende: Akt-1-Miete bezahlt in der Gratisversion.
    static func showsUnlockCard(outcome: Outcome?, pro: Bool) -> Bool {
        outcome == .paywall && !pro
    }

    /// Miete von Akt 2 für die Freischalt-Karte.
    static func nextActRent(difficulty: Int, curios: [String], catalog: Catalog) -> Int {
        Economy.rent(act: 2, difficulty: difficulty, curios: curios, catalog: catalog)
    }

    /// Sammelbuch: Gratis sieht freie Stücke als sammelbar, Pro-Stücke als „mit Pro“.
    static func itemCollectible(_ item: ItemDef, pro: Bool) -> Bool { pro || item.free }
}
