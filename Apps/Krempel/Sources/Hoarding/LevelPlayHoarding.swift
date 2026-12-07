// Nur im Release-Build vorhanden: LevelPlay wird über levelplay.yml verlinkt, wenn KREMPEL_LEVELPLAY=true
// ist. CI und Screenshots bauen ohne SDK; dann entfällt diese Datei und die App bleibt werbefrei.
#if canImport(IronSource)
@preconcurrency import IronSource
import SwiftUI
import UIKit

/// Unity LevelPlay 9.5.0 (SPM-Produkt UnityMediationSDK, Swift-Modul IronSource), Netzwerk ironSource Ads.
/// Formate: Banner 320×50 (Start, Sammelbuch), Interstitial (nur Laufende), Rewarded („Kisten nachfüllen“).
/// API nach LevelPlay-Doku (docs.unity.com/grow/levelplay/sdk/ios): LPMInterstitialAd/LPMRewardedAd
/// mit `init(adUnitId:)`, `setDelegate`, `loadAd()`, `isAdReady()`, `showAd(viewController:placementName:)`.
@MainActor
final class LevelPlayHoarding: HoardingService {
    private var interstitial: LPMInterstitialAd?
    private var rewarded: LPMRewardedAd?
    private let interstitialRelay = InterstitialRelay()
    private let rewardedRelay = RewardedRelay()
    private var changed: (@MainActor () -> Void)?

    func start(appKey: String, tailored: Bool, done: @escaping @MainActor (Bool) -> Void) {
        // Datenschutz-Signale gehören laut LevelPlay-Doku vor die Initialisierung.
        LPMPrivacySettings.setCOPPA(false)
        updateConsent(tailored: tailored)
        let request = LPMInitRequestBuilder(appKey: appKey).build()
        LevelPlay.initWith(request) { _, error in
            let ok = (error == nil)
            Task { @MainActor in done(ok) }
        }
    }

    /// Personalisiert nur mit Ja am Bannerplatz UND ATT-Erlaubnis; sonst DSGVO nein, CCPA „nicht verkaufen“.
    func updateConsent(tailored: Bool) {
        LPMPrivacySettings.setGDPRConsent(tailored)
        LPMPrivacySettings.setCCPA(!tailored)
    }

    func prepare(interstitialUnit: String?, rewardedUnit: String?, changed: @escaping @MainActor () -> Void) {
        self.changed = changed
        let notify: () -> Void = { [weak self] in
            let target = self
            Task { @MainActor in target?.changed?() }
        }
        if let interstitialUnit, interstitial == nil {
            let ad = LPMInterstitialAd(adUnitId: interstitialUnit)
            interstitialRelay.onChange = notify
            interstitialRelay.reload = { [weak ad] in ad?.loadAd() }
            ad.setDelegate(interstitialRelay)
            ad.loadAd()
            interstitial = ad
        }
        if let rewardedUnit, rewarded == nil {
            let ad = LPMRewardedAd(adUnitId: rewardedUnit)
            rewardedRelay.onChange = notify
            rewardedRelay.reload = { [weak ad] in ad?.loadAd() }
            ad.setDelegate(rewardedRelay)
            ad.loadAd()
            rewarded = ad
        }
    }

    var interstitialReady: Bool { interstitial?.isAdReady() ?? false }
    var rewardedReady: Bool { rewarded?.isAdReady() ?? false }

    func showInterstitial(closed: @escaping @MainActor () -> Void) -> Bool {
        guard let ad = interstitial, ad.isAdReady(), let presenter = Self.presenter() else { return false }
        interstitialRelay.onClosed = {
            Task { @MainActor in closed() }
        }
        ad.showAd(viewController: presenter, placementName: nil)
        return true
    }

    func showRewarded(finished: @escaping @MainActor (Bool) -> Void) -> Bool {
        guard let ad = rewarded, ad.isAdReady(), let presenter = Self.presenter() else { return false }
        rewardedRelay.arm { earned in
            Task { @MainActor in finished(earned) }
        }
        ad.showAd(viewController: presenter, placementName: nil)
        return true
    }

    /// Oberster sichtbarer Controller des Schlüsselfensters (LevelPlay braucht einen Presenter).
    private static func presenter() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }
        let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first
        var top = window?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}

/// Delegate des Vollbilds. Eigenes Objekt je Format (Doku: jede Anzeige ihr eigener Delegate).
final class InterstitialRelay: NSObject, LPMInterstitialAdDelegate {
    var onChange: (() -> Void)?
    var onClosed: (() -> Void)?
    var reload: (() -> Void)?

    func didLoadAd(with adInfo: LPMAdInfo) { onChange?() }
    func didFailToLoadAd(withAdUnitId adUnitId: String, error: Error) { onChange?() }
    func didChangeAdInfo(_ adInfo: LPMAdInfo) {}
    func didDisplayAd(with adInfo: LPMAdInfo) {}
    func didFailToDisplayAd(with adInfo: LPMAdInfo, error: Error) { finish() }
    func didClickAd(with adInfo: LPMAdInfo) {}
    func didCloseAd(with adInfo: LPMAdInfo) { finish() }

    private func finish() {
        let closed = onClosed
        onClosed = nil
        closed?()
        // Nach dem Anzeigen die nächste Anzeige laden (Doku).
        reload?()
        onChange?()
    }
}

/// Delegate des Belohnungsvideos. Laut Doku können `didRewardAd` und `didCloseAd` in beliebiger
/// Reihenfolge kommen; die Belohnung zählt auch, wenn sie kurz nach dem Schließen eintrifft.
final class RewardedRelay: NSObject, LPMRewardedAdDelegate {
    var onChange: (() -> Void)?
    var reload: (() -> Void)?
    private var pending: ((Bool) -> Void)?
    private var earned = false
    private var closed = false

    func arm(_ finished: @escaping (Bool) -> Void) {
        pending = finished
        earned = false
        closed = false
    }

    func didLoadAd(with adInfo: LPMAdInfo) { onChange?() }
    func didFailToLoadAd(withAdUnitId adUnitId: String, error: Error) { onChange?() }
    func didChangeAdInfo(_ adInfo: LPMAdInfo) {}
    func didDisplayAd(with adInfo: LPMAdInfo) {}
    func didFailToDisplayAd(with adInfo: LPMAdInfo, error: Error) { settle(false) }
    func didClickAd(with adInfo: LPMAdInfo) {}

    func didRewardAd(with adInfo: LPMAdInfo, reward: LPMReward) {
        earned = true
        if closed { settle(true) }
    }

    func didCloseAd(with adInfo: LPMAdInfo) {
        closed = true
        if earned {
            settle(true)
        } else {
            // Kurz auf eine nachlaufende Belohnung warten.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                guard let self else { return }
                self.settle(self.earned)
            }
        }
    }

    private func settle(_ value: Bool) {
        guard let done = pending else { return }
        pending = nil
        done(value)
        reload?()
        onChange?()
    }
}

/// SwiftUI-Hülle um einen kleinen Controller für das Banner.
struct HoardingBannerHost: UIViewControllerRepresentable {
    let unit: String

    func makeUIViewController(context: Context) -> HoardingBannerController {
        HoardingBannerController(unit: unit)
    }

    func updateUIViewController(_ controller: HoardingBannerController, context: Context) {}

    static func dismantleUIViewController(_ controller: HoardingBannerController, coordinator: ()) {
        controller.tearDown()
    }
}

final class HoardingBannerController: UIViewController {
    private let unit: String
    private var banner: LPMBannerAdView?
    private var requested = false

    init(unit: String) {
        self.unit = unit
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) wird nicht unterstützt") }

    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        guard !requested else { return }
        requested = true
        view.backgroundColor = .clear
        let config = LPMBannerAdViewConfigBuilder()
            .set(adSize: LPMAdSize.banner())
            .build()
        let ad = LPMBannerAdView(adUnitId: unit, config: config)
        ad.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(ad)
        NSLayoutConstraint.activate([
            ad.widthAnchor.constraint(equalToConstant: 320),
            ad.heightAnchor.constraint(equalToConstant: 50),
            ad.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            ad.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
        banner = ad
        ad.loadAd(with: self)
    }

    func tearDown() {
        banner?.destroy()
        banner?.removeFromSuperview()
        banner = nil
    }
}
#endif
