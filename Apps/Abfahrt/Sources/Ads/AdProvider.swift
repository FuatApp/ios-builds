import UIKit

/// Schnittstelle zu genau einem Werbe-SDK. Nur `AdsManager` erzeugt und ruft Provider auf, und
/// erst, nachdem `AdGate.decide` `.run` geliefert hat — vorher wird kein SDK angesprochen.
@MainActor
protocol AdProvider: AnyObject {
    /// SDK initialisieren (einmal je Prozess). Einwilligung wird VOR dem Start gesetzt.
    /// `completion(true)` = bereit; immer auf dem Main Actor.
    func start(personalized: Bool, consentTimestamp: Int, completion: @escaping @MainActor (Bool) -> Void)
    /// Geänderte Einwilligung an das laufende SDK geben.
    func updateConsent(personalized: Bool, consentTimestamp: Int)

    var hasBanner: Bool { get }
    /// Neue Banner-Ansicht (noch nicht geladen) oder nil, wenn das Format aus ist.
    func makeBanner() -> UIView?
    /// Banner hängt in einem Fenster → laden (LevelPlay braucht einen View-Controller).
    func loadBanner(_ banner: UIView, presenter: UIViewController?)
    func destroyBanner(_ banner: UIView)

    /// Interstitial vorladen; danach lädt der Provider nach jedem Schließen selbst nach,
    /// bis `dropInterstitial()` gerufen wird.
    func preloadInterstitial()
    func dropInterstitial()
    var interstitialReady: Bool { get }
    /// Zeigen; false, wenn nichts geladen ist oder kein View-Controller da ist.
    func showInterstitial(from presenter: UIViewController?) -> Bool
}

enum AdPresenter {
    /// Oberster sichtbarer View-Controller des aktiven Fensters.
    @MainActor
    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }
        let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}
