#if canImport(IronSource)
import UIKit
import IronSource

/// Unity LevelPlay (ironSource) SDK 9.5.0 über SPM (Produkt UnityMediationSDK, Modul IronSource).
/// Hauptanbieter; nur Nicht-Google-Netze (kein AdMob-Adapter eingebunden).
/// Signaturen geprüft gegen die Header von IronSource9.5.0.zip (SHA-256 = Package.swift-Checksum).
@MainActor
final class LevelPlayProvider: NSObject, AdProvider {
    private let appKey: String
    private let bannerUnit: String?
    private let interstitialUnit: String?

    private var interstitial: LPMInterstitialAd?
    private var interstitialLoaded = false
    private var interstitialLoading = false
    private var interstitialWanted = false

    init(appKey: String, bannerUnit: String?, interstitialUnit: String?) {
        self.appKey = appKey
        self.bannerUnit = bannerUnit
        self.interstitialUnit = interstitialUnit
        super.init()
    }

    // MARK: Start + Einwilligung

    func start(personalized: Bool, consentTimestamp: Int, completion: @escaping @MainActor (Bool) -> Void) {
        // Datenschutz-Flags VOR dem Init (COPPA/CCPA laut Doku zwingend davor). Keine Kinder-App.
        LPMPrivacySettings.setCOPPA(false)
        updateConsent(personalized: personalized, consentTimestamp: consentTimestamp)
        let request = LPMInitRequestBuilder(appKey: appKey).build()
        LevelPlay.initWith(request) { _, error in
            let ok = error == nil
            Task { @MainActor in completion(ok) }
        }
    }

    /// GDPR: true = Einwilligung in personalisierte Werbung. CCPA: true = „Do not sell" (Opt-out).
    func updateConsent(personalized: Bool, consentTimestamp: Int) {
        LPMPrivacySettings.setGDPRConsent(personalized)
        LPMPrivacySettings.setCCPA(!personalized)
    }

    // MARK: Banner (320×50, feste Größe)

    var hasBanner: Bool { bannerUnit != nil }

    func makeBanner() -> UIView? {
        guard let bannerUnit else { return nil }
        let config = LPMBannerAdViewConfigBuilder()
            .set(adSize: LPMAdSize.banner())
            .build()
        return LPMBannerAdView(adUnitId: bannerUnit, config: config)
    }

    func loadBanner(_ banner: UIView, presenter: UIViewController?) {
        guard let view = banner as? LPMBannerAdView, let presenter else { return }
        view.loadAd(with: presenter)
    }

    func destroyBanner(_ banner: UIView) {
        (banner as? LPMBannerAdView)?.destroy()
    }

    // MARK: Interstitial

    func preloadInterstitial() {
        guard let interstitialUnit else { return }
        interstitialWanted = true
        if interstitial == nil {
            let ad = LPMInterstitialAd(adUnitId: interstitialUnit)
            ad.setDelegate(self)
            interstitial = ad
            interstitialLoaded = false
        }
        guard !interstitialLoaded, !interstitialLoading, let ad = interstitial else { return }
        interstitialLoading = true
        ad.loadAd()
    }

    func dropInterstitial() {
        interstitialWanted = false
        interstitial = nil
        interstitialLoaded = false
        interstitialLoading = false
    }

    var interstitialReady: Bool { interstitialLoaded && (interstitial?.isAdReady() ?? false) }

    func showInterstitial(from presenter: UIViewController?) -> Bool {
        guard interstitialReady, let ad = interstitial, let presenter else { return false }
        interstitialLoaded = false
        ad.showAd(viewController: presenter, placementName: nil)
        return true
    }

    fileprivate func didLoadInterstitial() {
        interstitialLoading = false
        interstitialLoaded = interstitial != nil
    }

    fileprivate func interstitialLoadFailed() {
        // Kein Sofort-Neuversuch; der nächste erlaubte Moment lädt neu.
        interstitialLoading = false
        interstitialLoaded = false
    }

    fileprivate func interstitialFinished() {
        interstitialLoaded = false
        interstitialLoading = false
        if interstitialWanted { preloadInterstitial() } // dasselbe Objekt darf neu laden
    }
}

// Callbacks kommen laut Doku auf dem Main Thread; trotzdem sauber auf den Main Actor wechseln.
extension LevelPlayProvider: LPMInterstitialAdDelegate {
    nonisolated func didLoadAd(with adInfo: LPMAdInfo) {
        Task { @MainActor in self.didLoadInterstitial() }
    }

    nonisolated func didFailToLoadAd(withAdUnitId adUnitId: String, error: Error) {
        Task { @MainActor in self.interstitialLoadFailed() }
    }

    nonisolated func didDisplayAd(with adInfo: LPMAdInfo) {}

    nonisolated func didFailToDisplayAd(with adInfo: LPMAdInfo, error: Error) {
        Task { @MainActor in self.interstitialFinished() }
    }

    nonisolated func didCloseAd(with adInfo: LPMAdInfo) {
        Task { @MainActor in self.interstitialFinished() }
    }
}
#endif
