import Foundation
import StoreKit
import UIKit

/// Bewertungsbitte (ab 1.1) im Erfolgsmoment: Das erste eigene Widget ist im Widget-Studio
/// gestaltet und der Nutzer ist zurück auf dem Dashboard. Selten (höchstens alle 120 Tage, iOS
/// begrenzt zusätzlich), nie in UI-Tests/Screenshots, nie über Paywall, Kauf oder Werbe-Abfrage.
struct StudioReviewNudge {
    static let pauseDays: Double = 120

    private enum Key {
        static let designed = "rating.widgetDesigned"
        static let lastAsked = "rating.lastAsked"
    }

    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    /// Ein Widget-Entwurf wurde wirklich gespeichert (nicht nur angesehen).
    func noteWidgetDesigned() { defaults.set(true, forKey: Key.designed) }

    var hasDesignedWidget: Bool { defaults.bool(forKey: Key.designed) }
    var lastAsked: Date? { defaults.object(forKey: Key.lastAsked) as? Date }

    /// Reine Regel. Uhr zurückgestellt (negativer Abstand) → lieber nicht fragen.
    static func isDue(hasDesignedWidget: Bool, lastAsked: Date?, now: Date,
                      automation: Bool, blockingUI: Bool) -> Bool {
        guard hasDesignedWidget, !automation, !blockingUI else { return false }
        guard let lastAsked else { return true }
        return now.timeIntervalSince(lastAsked) >= pauseDays * 86_400
    }

    /// true = jetzt fragen; der Zeitpunkt wird sofort gemerkt (keine Serie bei schnellem Hin und Her).
    func claim(now: Date = Date(), automation: Bool, blockingUI: Bool) -> Bool {
        guard Self.isDue(hasDesignedWidget: hasDesignedWidget, lastAsked: lastAsked, now: now,
                         automation: automation, blockingUI: blockingUI) else { return false }
        defaults.set(now, forKey: Key.lastAsked)
        return true
    }

    /// Systemdialog über die aktive Szene (iOS entscheidet selbst, ob er erscheint).
    @MainActor
    static func present() {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard let scene else { return }
        AppStore.requestReview(in: scene)
    }
}
