import Foundation
import StoreKit
import UIKit

/// Bitte um eine Bewertung (ab 1.3), nur in einem echten Erfolgsmoment: Ein NEUER Kauf liegt
/// sicher im Tresor. Bearbeiten zählt nicht, das Reklamations-PDF auch nicht (wer reklamiert,
/// hat gerade Ärger mit einem Gerät).
///
/// Selten mit Absicht: frühestens nach dem dritten neuen Eintrag, danach erst wieder nach
/// drei weiteren neuen Einträgen UND mindestens 120 Tagen. Nie in UI-Tests, Screenshot-Läufen
/// oder Unit-Tests. Ob iOS den Dialog dann wirklich zeigt, entscheidet iOS selbst.
enum RatingInvite {
    static let entriesKey = "vault.rating.newEntries"
    static let lastAskedKey = "vault.rating.lastAsked"
    /// Neue Einträge seit der letzten Bitte, bevor (wieder) gefragt wird.
    static let entriesBeforeAsking = 3
    /// Mindestabstand zwischen zwei Bitten.
    static let quietDays = 120

    /// Reine Regel, ohne Nebenwirkung.
    static func isDue(newEntries: Int, lastAsked: Date?, now: Date, automated: Bool) -> Bool {
        guard !automated, newEntries >= entriesBeforeAsking else { return false }
        guard let lastAsked else { return true }
        return now.timeIntervalSince(lastAsked) >= Double(quietDays) * 86_400
    }

    /// Zählt einen neuen Eintrag und merkt sich, ob jetzt gefragt wird. `true` = jetzt fragen.
    /// Nach einer Bitte beginnt die Zählung neu.
    @discardableResult
    static func register(defaults: UserDefaults, now: Date, automated: Bool) -> Bool {
        guard !automated else { return false }
        let entries = defaults.integer(forKey: entriesKey) + 1
        let lastAsked = defaults.object(forKey: lastAskedKey) as? Date
        guard isDue(newEntries: entries, lastAsked: lastAsked, now: now, automated: automated) else {
            defaults.set(entries, forKey: entriesKey)
            return false
        }
        defaults.set(0, forKey: entriesKey)
        defaults.set(now, forKey: lastAskedKey)
        return true
    }

    /// Echter Aufruf nach dem Sichern eines neuen Eintrags (AddPurchaseView).
    /// Fragt kurz verzögert, damit das Formular erst schließt und die Bitte über dem Tresor erscheint.
    @MainActor
    static func newEntrySecured() {
        guard register(defaults: .standard, now: .now, automated: isAutomated) else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }) else { return }
            AppStore.requestReview(in: scene)
        }
    }

    private static var isAutomated: Bool {
        let args = CommandLine.arguments
        return args.contains("-uitest")
            || args.contains("-uiScreenshots")
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}
