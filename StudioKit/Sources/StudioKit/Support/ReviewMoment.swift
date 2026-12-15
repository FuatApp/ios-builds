import StoreKit
import UIKit

/// Bewertungs-Prompt im Glücksmoment: Apps rufen `ReviewMoment.celebrate()` genau dort auf,
/// wo der Nutzer gerade etwas geschafft hat (Streak erreicht, PDF exportiert, x-ter Eintrag).
/// Bewertungen sind der stärkste organische Ranking-Faktor — aber nur, wenn der Prompt im
/// richtigen Moment kommt und nicht nervt.
///
/// Regeln (bewusst konservativ, Apple drosselt ohnehin auf max. 3 Prompts/365 Tage):
/// - fragt erst ab dem 3. Glücksmoment (der Nutzer hat die App dann wirklich benutzt)
/// - höchstens einmal pro App-Version
/// - nie in UI-Tests/Screenshot-Läufen
public enum ReviewMoment {

    private static let countKey = "studio.reviewMoment.count"
    private static let promptedVersionKey = "studio.reviewMoment.promptedVersion"
    /// Ab dem wievielten Glücksmoment gefragt wird.
    private static let threshold = 3

    /// An echten Erfolgs-Stellen aufrufen. Zählt hoch und fragt beim Erreichen der
    /// Schwelle EINMAL pro Version nach einer Bewertung. Safe für mehrfaches Aufrufen.
    @MainActor
    public static func celebrate() {
        let args = CommandLine.arguments
        guard !args.contains("-uitest"), !args.contains("-uiScreenshots") else { return }

        let defaults = UserDefaults.standard
        let count = defaults.integer(forKey: countKey) + 1
        defaults.set(count, forKey: countKey)

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        guard count >= threshold, defaults.string(forKey: promptedVersionKey) != version else { return }

        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else { return }

        defaults.set(version, forKey: promptedVersionKey)
        AppStore.requestReview(in: scene)
    }
}
