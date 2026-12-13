// Nur im Release-Build vorhanden: LUMENSPUR_LEVELPLAY=true bindet über levelplay.yml das Paket ein.
// Ohne das Modul IronSource (CI, Store-Bilder, Tests) entfällt diese Datei vollständig.
#if canImport(IronSource)
@preconcurrency import IronSource
import SwiftUI
import UIKit

/// Werbung über Unity LevelPlay 9.5.0, einziges Netzwerk ironSource Ads.
/// Vollbild nach dem Sichern, freiwilliges Video für einen Probe-Gutschein, Banner in Galerie/Einstellungen.
@MainActor
final class LanternLevelPlay: LanternEngine {
    private var fullscreen: LPMInterstitialAd?
    private var bonusReel: LPMRewardedAd?
    private let fullscreenListener = FullscreenListener()
    private let bonusListener = BonusListener()

    func start(appKey key: String, personalized: Bool, done: @escaping @MainActor (Bool) -> Void) {
        // Lumenspur richtet sich nicht an Kinder; Einwilligungen werden vor dem Start gesetzt.
        let forChildren = false
        LPMPrivacySettings.setCOPPA(forChildren)
        updateConsent(personalized: personalized)
        let opening = LPMInitRequestBuilder(appKey: key).build()
        LevelPlay.initWith(opening) { _, failure in
            let succeeded = (failure == nil)
            Task { @MainActor in done(succeeded) }
        }
    }

    /// Personalisierung nur mit ATT-Erlaubnis: sonst keine DSGVO-Einwilligung und CCPA-Opt-out.
    func updateConsent(personalized matchInterests: Bool) {
        LPMPrivacySettings.setGDPRConsent(matchInterests)
        LPMPrivacySettings.setCCPA(matchInterests == false)
    }

    func prepare(interstitial: String?, rewarded: String?) {
        if fullscreen == nil, let unitID = interstitial {
            let ad = LPMInterstitialAd(adUnitId: unitID)
            fullscreenListener.reload = { [weak ad] in ad?.loadAd() }
            ad.setDelegate(fullscreenListener)
            ad.loadAd()
            fullscreen = ad
        }
        if bonusReel == nil, let unitID = rewarded {
            let ad = LPMRewardedAd(adUnitId: unitID)
            bonusListener.reload = { [weak ad] in ad?.loadAd() }
            ad.setDelegate(bonusListener)
            ad.loadAd()
            bonusReel = ad
        }
    }

    func standDown() {
        fullscreen = nil
        bonusReel = nil
    }

    var fullscreenLoaded: Bool { fullscreen?.isAdReady() ?? false }
    var bonusLoaded: Bool { bonusReel?.isAdReady() ?? false }

    func presentInterstitial(closed: @escaping @MainActor () -> Void) -> Bool {
        guard let ad = fullscreen, ad.isAdReady(), let host = Self.topController() else { return false }
        fullscreenListener.onDismiss = { Task { @MainActor in closed() } }
        ad.showAd(viewController: host, placementName: nil)
        return true
    }

    func presentRewarded(earned: @escaping @MainActor (Bool) -> Void) -> Bool {
        guard let ad = bonusReel, ad.isAdReady(), let host = Self.topController() else { return false }
        bonusListener.arm { outcome in Task { @MainActor in earned(outcome) } }
        ad.showAd(viewController: host, placementName: nil)
        return true
    }

    /// Oberster sichtbarer Controller; das SDK legt das Vollbild darüber.
    static func topController() -> UIViewController? {
        let active = UIApplication.shared.connectedScenes.lazy
            .compactMap { candidate in candidate as? UIWindowScene }
            .first { candidate in candidate.activationState == .foregroundActive }
        var top = active?.windows.first { $0.isKeyWindow }?.rootViewController
        while let shown = top?.presentedViewController { top = shown }
        return top
    }
}

/// Rückmeldungen des Vollbilds; nach dem Schließen wird das nächste geladen.
final class FullscreenListener: NSObject, LPMInterstitialAdDelegate {
    var reload: (() -> Void)?
    var onDismiss: (() -> Void)?

    func didLoadAd(with adInfo: LPMAdInfo) {}
    func didFailToLoadAd(withAdUnitId adUnitId: String, error: Error) {}
    func didDisplayAd(with adInfo: LPMAdInfo) {}
    func didClickAd(with adInfo: LPMAdInfo) {}
    func didChangeAdInfo(_ adInfo: LPMAdInfo) {}
    func didFailToDisplayAd(with adInfo: LPMAdInfo, error: Error) { finish() }
    func didCloseAd(with adInfo: LPMAdInfo) { finish() }

    private func finish() {
        let pending = onDismiss
        onDismiss = nil
        pending?()
        reload?()
    }
}

/// Rückmeldungen des freiwilligen Videos. Belohnung und Schließen können in beliebiger Folge kommen;
/// fehlt die Belohnung beim Schließen, wird kurz auf sie gewartet.
final class BonusListener: NSObject, LPMRewardedAdDelegate {
    var reload: (() -> Void)?
    private var report: ((Bool) -> Void)?
    private var earnedPrize = false
    private var dismissed = false

    func arm(_ report: @escaping (Bool) -> Void) {
        self.report = report
        earnedPrize = false
        dismissed = false
    }

    func didLoadAd(with adInfo: LPMAdInfo) {}
    func didFailToLoadAd(withAdUnitId adUnitId: String, error: Error) {}
    func didDisplayAd(with adInfo: LPMAdInfo) {}
    func didClickAd(with adInfo: LPMAdInfo) {}
    func didChangeAdInfo(_ adInfo: LPMAdInfo) {}
    func didFailToDisplayAd(with adInfo: LPMAdInfo, error: Error) { settle(false) }

    func didRewardAd(with adInfo: LPMAdInfo, reward: LPMReward) {
        earnedPrize = true
        if dismissed { settle(true) }
    }

    func didCloseAd(with adInfo: LPMAdInfo) {
        dismissed = true
        if earnedPrize {
            settle(true)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let listener = self else { return }
                listener.settle(listener.earnedPrize)
            }
        }
    }

    private func settle(_ outcome: Bool) {
        guard let pending = report else { return }
        report = nil
        pending(outcome)
        reload?()
    }
}

/// Banner 320×50 für Galerie und Einstellungen.
struct LanternBannerStrip: UIViewRepresentable {
    let slotID: String

    func makeUIView(context: Context) -> BannerMount { BannerMount(slotID: slotID) }
    func updateUIView(_ uiView: BannerMount, context: Context) {}
    static func dismantleUIView(_ uiView: BannerMount, coordinator: ()) { uiView.teardown() }
}

final class BannerMount: UIView {
    private let slotID: String
    private var strip: LPMBannerAdView?

    init(slotID: String) {
        self.slotID = slotID
        super.init(frame: CGRect(origin: .zero, size: CGSize(width: 320, height: 50)))
    }

    @available(*, unavailable)
    required init?(coder decoder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, strip == nil, let host = hostingController() else { return }
        let layout = LPMBannerAdViewConfigBuilder().set(adSize: LPMAdSize.banner()).build()
        let fresh = LPMBannerAdView(adUnitId: slotID, config: layout)
        fresh.frame = bounds
        fresh.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin]
        addSubview(fresh)
        strip = fresh
        fresh.loadAd(with: host)
    }

    /// Erster Controller in der Responder-Kette; LevelPlay zeigt Klickziele darüber an.
    private func hostingController() -> UIViewController? {
        var hop: UIResponder? = self
        while let step = hop {
            if let owner = step as? UIViewController { return owner }
            hop = step.next
        }
        return nil
    }

    func teardown() {
        strip?.destroy()
        strip?.removeFromSuperview()
        strip = nil
    }
}
#endif
