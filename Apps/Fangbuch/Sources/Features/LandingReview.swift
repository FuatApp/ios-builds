import Foundation
import StoreKit
import UIKit

/// Bewertungsfrage von Fangbuch, ab 1.3 mit eigener, prüfbarer Regel.
///
/// Gefragt wird nur im Erfolgsmoment: ein NEUER Fang ist gespeichert (Bearbeiten zählt nicht).
/// Und auch dann selten:
/// - frühestens beim 3. solchen Moment (wer drei Fänge eingetragen hat, kennt die App),
/// - höchstens einmal je App-Version und nie öfter als alle 120 Tage
///   (Apple selbst zeigt den Dialog ohnehin höchstens dreimal in 365 Tagen),
/// - nie unter XCTest, UI-Test oder Screenshot-Lauf.
enum LandingReviewRule {
    static let firstAskAtLanding = 3
    static let quietDays = 120

    static func shouldAsk(landings: Int, version: String, lastAskedVersion: String?,
                          lastAskedAt: Date?, now: Date, automated: Bool) -> Bool {
        guard !automated, landings >= firstAskAtLanding else { return false }
        guard let lastAskedAt else { return true }
        guard lastAskedVersion != version else { return false }
        return now.timeIntervalSince(lastAskedAt) >= Double(quietDays) * 86_400
    }
}

/// Zählt Erfolgsmomente und stößt bei Bedarf den System-Dialog an.
@MainActor
final class LandingReview {
    static let landingsKey = "fangbuch.review.landings"
    static let versionKey = "fangbuch.review.askedVersion"
    static let dateKey = "fangbuch.review.askedAt"

    private let store: UserDefaults
    private let automated: Bool
    private let version: String
    private let clock: () -> Date
    private let present: @MainActor () -> Void

    init(store: UserDefaults, automated: Bool, version: String,
         clock: @escaping () -> Date = { Date() },
         present: @escaping @MainActor () -> Void) {
        self.store = store
        self.automated = automated
        self.version = version
        self.clock = clock
        self.present = present
    }

    static let shared = LandingReview(
        store: .standard,
        automated: JettyBoardRules.isAutomated(arguments: ProcessInfo.processInfo.arguments,
                                               environment: ProcessInfo.processInfo.environment),
        version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?",
        present: LandingReview.askSystem)

    /// Ein Erfolgsmoment ist passiert. Gibt zurück, ob gefragt wurde.
    @discardableResult
    func landed() -> Bool {
        guard !automated else { return false }
        let landings = store.integer(forKey: Self.landingsKey) + 1
        store.set(landings, forKey: Self.landingsKey)
        let now = clock()
        guard LandingReviewRule.shouldAsk(landings: landings, version: version,
                                          lastAskedVersion: store.string(forKey: Self.versionKey),
                                          lastAskedAt: store.object(forKey: Self.dateKey) as? Date,
                                          now: now, automated: automated) else { return false }
        store.set(version, forKey: Self.versionKey)
        store.set(now, forKey: Self.dateKey)
        present()
        return true
    }

    /// Kurz nach dem Schließen des Erfassen-Sheets, damit der Dialog nicht in dessen Animation fällt.
    private static func askSystem() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }) else { return }
            AppStore.requestReview(in: scene)
        }
    }
}
