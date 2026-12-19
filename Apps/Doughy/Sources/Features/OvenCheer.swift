import Foundation
import StoreKit
import UIKit

/// Die Bewertungsbitte von Doughy (ab 1.2). Sie kommt nur nach einem echten Backerfolg:
/// ein frisch gefeierter Meilenstein (nachdem die Karte geschlossen ist) oder ein gut bewertetes Brot.
/// Selten: erst ab dem dritten Erfolg, höchstens einmal je App-Version und frühestens 120 Tage nach
/// der letzten Bitte. Nie in UI-Tests, Screenshot- oder Reel-Läufen. iOS drosselt zusätzlich selbst.
enum OvenCheer {
    enum Win: Equatable {
        /// Meilenstein-Karte gesehen und geschlossen.
        case milestone
        /// Brot neu ins Journal gelegt, mit dieser Sternezahl.
        case loaf(stars: Int)
    }

    /// Ab dieser Zahl gesammelter Erfolge darf gefragt werden.
    static let winsNeeded = 3
    /// Mindestabstand zwischen zwei Bitten.
    static let restDays = 120
    /// Ab so vielen Sternen zählt ein Brot als Erfolg.
    static let proudStars = 4

    static let winsKey = "doughy.cheer.wins"
    static let versionKey = "doughy.cheer.version"
    static let dateKey = "doughy.cheer.date"

    /// Ob dieser Moment überhaupt als Erfolg zählt.
    static func counts(_ win: Win) -> Bool {
        switch win {
        case .milestone: return true
        case .loaf(let stars): return stars >= proudStars
        }
    }

    /// Reine Regel: darf jetzt gefragt werden?
    static func mayAsk(wins: Int, lastVersion: String?, version: String,
                       lastAsked: Date?, now: Date, automation: Bool) -> Bool {
        guard !automation, wins >= winsNeeded, lastVersion != version else { return false }
        if let lastAsked, now.timeIntervalSince(lastAsked) < Double(restDays) * 86_400 { return false }
        return true
    }

    /// Zählt den Erfolg und gibt zurück, ob jetzt gefragt werden soll; merkt sich die Bitte dann sofort.
    @discardableResult
    static func record(_ win: Win, store: UserDefaults, version: String,
                       now: Date, automation: Bool) -> Bool {
        guard !automation, counts(win) else { return false }
        let wins = store.integer(forKey: winsKey) + 1
        store.set(wins, forKey: winsKey)
        let lastAsked = store.object(forKey: dateKey) as? Date
        guard mayAsk(wins: wins, lastVersion: store.string(forKey: versionKey), version: version,
                     lastAsked: lastAsked, now: now, automation: automation) else { return false }
        store.set(version, forKey: versionKey)
        store.set(now, forKey: dateKey)
        return true
    }

    // MARK: Echte App

    /// UI-Tests, Screenshots, Reels, XCTest-Host und Marketing-Konfiguration fragen nie.
    static var isAutomation: Bool {
        let args = CommandLine.arguments
        var automation = args.contains("-uitest") || args.contains("-uiScreenshots")
            || args.contains("-reelMode")
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #if DOUGHY_MARKETING
        automation = true
        #endif
        return automation
    }

    /// An der Erfolgsstelle aufrufen. Die Bitte kommt mit kurzer Verzögerung, damit gerade
    /// schließende Sheets nicht mit dem Systemfenster kollidieren.
    @MainActor
    static func celebrate(_ win: Win) {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        guard record(win, store: .standard, version: version, now: .now, automation: isAutomation) else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }) else { return }
            AppStore.requestReview(in: scene)
        }
    }
}
