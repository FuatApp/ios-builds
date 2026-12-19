#if canImport(StartApp)
import UIKit
import StartApp

/// Start.io iOS SDK 4.15.0 (Reserve-Anbieter). Nur einkompiliert, wenn tools/fetch-startio.sh
/// das xcframework geprüft geladen hat (project.yml-Include startio.yml).
@MainActor
final class StartioProvider: NSObject, AdProvider {
    private let appID: String
    private var interstitial: STAStartAppAd?
    private var interstitialLoaded = false
    private var interstitialWanted = false

    init(appID: String) {
        self.appID = appID
        super.init()
    }

    // MARK: Start + Einwilligung

    func start(personalized: Bool, consentTimestamp: Int, completion: @escaping @MainActor (Bool) -> Void) {
        let sdkOrNil: STAStartAppSDK? = STAStartAppSDK.sharedInstance()
        guard let sdk = sdkOrNil else {
            completion(false)
            return
        }
        sdk.consentDialogEnabled = false // eigene Abfrage, kein SDK-Dialog
        #if DEBUG
        sdk.testAdsEnabled = true
        #endif
        sdk.initialize(withAppID: appID) { error in
            let ok = error == nil
            Task { @MainActor in completion(ok) }
        }
        // Start.io empfiehlt, die Einwilligung direkt nach dem Initialisieren zu übergeben.
        updateConsent(personalized: personalized, consentTimestamp: consentTimestamp)
    }

    /// GDPR-Flag „pas": true = personalisiert. Zeitstempel = Zeitpunkt der Entscheidung (Sekunden).
    func updateConsent(personalized: Bool, consentTimestamp: Int) {
        STAStartAppSDK.sharedInstance()?.setUserConsent(personalized, forConsentType: "pas",
                                                        withTimestamp: consentTimestamp)
    }

    // MARK: Banner

    var hasBanner: Bool { true }

    func makeBanner() -> UIView? {
        let bannerOrNil: STABannerView? = STABannerView(size: STA_PortraitAdSize_320x50,
                                                       autoOrigin: STAAdOrigin_Bottom,
                                                       adPreferences: nil,
                                                       withDelegate: nil)
        return bannerOrNil
    }

    /// Laut Start.io-Doku lädt der Banner, sobald er in einer View hängt.
    func loadBanner(_ banner: UIView, presenter: UIViewController?) {}

    func destroyBanner(_ banner: UIView) {
        (banner as? STABannerView)?.hideBanner()
    }

    // MARK: Interstitial

    func preloadInterstitial() {
        interstitialWanted = true
        guard interstitial == nil else { return }
        let adOrNil: STAStartAppAd? = STAStartAppAd()
        guard let ad = adOrNil else { return }
        interstitial = ad
        interstitialLoaded = false
        ad.load(withDelegate: self)
    }

    func dropInterstitial() {
        interstitialWanted = false
        interstitial = nil
        interstitialLoaded = false
    }

    var interstitialReady: Bool { interstitialLoaded && (interstitial?.isReady() ?? false) }

    func showInterstitial(from presenter: UIViewController?) -> Bool {
        guard interstitialReady, let ad = interstitial else { return false }
        ad.show()
        return true
    }

    fileprivate func didLoadInterstitial() { interstitialLoaded = true }

    fileprivate func interstitialFinished() {
        // Nach Schließen/Fehler frische Instanz für den nächsten erlaubten Moment.
        let wanted = interstitialWanted
        dropInterstitial()
        if wanted { preloadInterstitial() }
    }

    fileprivate func interstitialLoadFailed() {
        // Kein Sofort-Neuversuch; der nächste erlaubte Moment lädt neu.
        interstitial = nil
        interstitialLoaded = false
    }
}

// Start.io-Header sind nicht auf Nullability annotiert → implizit entpackte Parameter.
// Swift-Namen laut CI (07.11.): das „Ad"-Suffix fällt weg (didLoad, failedLoad, didClose, failedShow).
extension StartioProvider: STADelegateProtocol {
    nonisolated func didLoad(_ ad: STAAbstractAd!) {
        Task { @MainActor in self.didLoadInterstitial() }
    }

    nonisolated func failedLoad(_ ad: STAAbstractAd!, withError error: Error!) {
        Task { @MainActor in self.interstitialLoadFailed() }
    }

    nonisolated func didClose(_ ad: STAAbstractAd!) {
        Task { @MainActor in self.interstitialFinished() }
    }

    nonisolated func failedShow(_ ad: STAAbstractAd!, withError error: Error!) {
        Task { @MainActor in self.interstitialFinished() }
    }
}
#endif
