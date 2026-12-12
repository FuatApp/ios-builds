// Existiert nur, wenn SKIPJAR_LEVELPLAY=true das Paket über levelplay.yml einbindet (Release).
// CI-, Test- und Store-Bild-Builds kennen das Modul IronSource nicht; dann bleibt diese Datei leer.
#if canImport(IronSource)
@preconcurrency import IronSource
import SwiftUI
import UIKit

/// Unity LevelPlay 9.5.0 (einziges Netzwerk: ironSource Ads) hinter dem Protokoll AdPipe.
@MainActor
final class IronPipe: AdPipe {
    private var interstitialAd: LPMInterstitialAd?
    private var rewardedAd: LPMRewardedAd?
    private let interstitialEvents = InterstitialEvents()
    private let rewardedEvents = RewardedEvents()

    func boot(appKey: String, personal: Bool, finished: @escaping @MainActor (Bool) -> Void) {
        // Skipjar ist keine Kinder-App; Einwilligungen stehen fest, bevor das SDK startet.
        let skipjarAimsAtKids = false
        LPMPrivacySettings.setCOPPA(skipjarAimsAtKids)
        setPersonal(personal)
        let launchRequest = LPMInitRequestBuilder(appKey: appKey).build()
        LevelPlay.initWith(launchRequest) { _, problem in
            let worked = problem == nil
            Task { @MainActor in finished(worked) }
        }
    }

    /// Ohne Tracking-Erlaubnis: keine DSGVO-Einwilligung, CCPA-Widerspruch gesetzt.
    func setPersonal(_ wantsMatchedAds: Bool) {
        LPMPrivacySettings.setGDPRConsent(wantsMatchedAds)
        LPMPrivacySettings.setCCPA(!wantsMatchedAds)
    }

    func warmUp(fullscreenUnit: String, videoUnit: String) {
        if interstitialAd == nil {
            let fresh = LPMInterstitialAd(adUnitId: fullscreenUnit)
            interstitialEvents.loadNext = { [weak fresh] in fresh?.loadAd() }
            fresh.setDelegate(interstitialEvents)
            fresh.loadAd()
            interstitialAd = fresh
        }
        if rewardedAd == nil {
            let fresh = LPMRewardedAd(adUnitId: videoUnit)
            rewardedEvents.loadNext = { [weak fresh] in fresh?.loadAd() }
            fresh.setDelegate(rewardedEvents)
            fresh.loadAd()
            rewardedAd = fresh
        }
    }

    var fullscreenReady: Bool { interstitialAd?.isAdReady() == true }
    var videoReady: Bool { rewardedAd?.isAdReady() == true }

    func showFullscreen(after: @escaping @MainActor () -> Void) -> Bool {
        guard let ad = interstitialAd, ad.isAdReady(), let stage = IronPipe.frontmost() else { return false }
        interstitialEvents.whenClosed = { Task { @MainActor in after() } }
        ad.showAd(viewController: stage, placementName: nil)
        return true
    }

    func showVideo(rewarded: @escaping @MainActor (Bool) -> Void) -> Bool {
        guard let ad = rewardedAd, ad.isAdReady(), let stage = IronPipe.frontmost() else { return false }
        rewardedEvents.begin { earned in Task { @MainActor in rewarded(earned) } }
        ad.showAd(viewController: stage, placementName: nil)
        return true
    }

    /// Der vorderste Controller der aktiven Szene, über den das SDK sein Vollbild legt.
    static func frontmost() -> UIViewController? {
        let liveScenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = liveScenes.first { $0.activationState == .foregroundActive } ?? liveScenes.first
        var front = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
        while let next = front?.presentedViewController { front = next }
        return front
    }
}

/// Vollbild-Rückmeldungen: nach dem Schließen (oder Fehlschlag) die nächste Anzeige laden.
final class InterstitialEvents: NSObject, LPMInterstitialAdDelegate {
    var loadNext: (() -> Void)?
    var whenClosed: (() -> Void)?

    func didLoadAd(with adInfo: LPMAdInfo) {}
    func didFailToLoadAd(withAdUnitId adUnitId: String, error: Error) {}
    func didDisplayAd(with adInfo: LPMAdInfo) {}
    func didClickAd(with adInfo: LPMAdInfo) {}
    func didChangeAdInfo(_ adInfo: LPMAdInfo) {}
    func didFailToDisplayAd(with adInfo: LPMAdInfo, error: Error) { closedOrFailed() }
    func didCloseAd(with adInfo: LPMAdInfo) { closedOrFailed() }

    private func closedOrFailed() {
        let callback = whenClosed
        whenClosed = nil
        callback?()
        loadNext?()
    }
}

/// Video-Rückmeldungen. Belohnung und Schließen kommen in beliebiger Reihenfolge; ohne Belohnung beim
/// Schließen wird 1,5 s auf eine verspätete gewartet.
final class RewardedEvents: NSObject, LPMRewardedAdDelegate {
    var loadNext: (() -> Void)?
    private var answer: ((Bool) -> Void)?
    private var gotReward = false
    private var wasClosed = false

    func begin(_ answer: @escaping (Bool) -> Void) {
        self.answer = answer
        gotReward = false
        wasClosed = false
    }

    func didLoadAd(with adInfo: LPMAdInfo) {}
    func didFailToLoadAd(withAdUnitId adUnitId: String, error: Error) {}
    func didDisplayAd(with adInfo: LPMAdInfo) {}
    func didClickAd(with adInfo: LPMAdInfo) {}
    func didChangeAdInfo(_ adInfo: LPMAdInfo) {}
    func didFailToDisplayAd(with adInfo: LPMAdInfo, error: Error) { deliver(false) }

    func didRewardAd(with adInfo: LPMAdInfo, reward: LPMReward) {
        gotReward = true
        if wasClosed { deliver(true) }
    }

    func didCloseAd(with adInfo: LPMAdInfo) {
        wasClosed = true
        guard !gotReward else { return deliver(true) }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(1500)) { [weak self] in
            guard let events = self else { return }
            events.deliver(events.gotReward)
        }
    }

    private func deliver(_ earned: Bool) {
        guard let callback = answer else { return }
        answer = nil
        callback(earned)
        loadNext?()
    }
}

/// 320×50-Banner als SwiftUI-Baustein.
struct IronBanner: UIViewRepresentable {
    let unit: String

    func makeUIView(context: Context) -> IronBannerHost { IronBannerHost(slotUnit: unit) }
    func updateUIView(_ uiView: IronBannerHost, context: Context) {}
    static func dismantleUIView(_ uiView: IronBannerHost, coordinator: ()) { uiView.release() }
}

final class IronBannerHost: UIView {
    static let standardSize = CGSize(width: 320, height: 50)
    private let slotUnit: String
    private var mountedBanner: LPMBannerAdView?

    init(slotUnit: String) {
        self.slotUnit = slotUnit
        super.init(frame: CGRect(origin: .zero, size: IronBannerHost.standardSize))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Skipjar baut Banner nur im Code.") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, mountedBanner == nil, let owner = nearestHostController() else { return }
        let sizing = LPMBannerAdViewConfigBuilder().set(adSize: LPMAdSize.banner()).build()
        let banner = LPMBannerAdView(adUnitId: slotUnit, config: sizing)
        banner.frame = bounds
        banner.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin]
        addSubview(banner)
        mountedBanner = banner
        banner.loadAd(with: owner)
    }

    /// Nächster ViewController über die Responder-Kette.
    private func nearestHostController() -> UIViewController? {
        sequence(first: self as UIResponder, next: { $0.next }).first { $0 is UIViewController } as? UIViewController
    }

    func release() {
        mountedBanner?.destroy()
        mountedBanner?.removeFromSuperview()
        mountedBanner = nil
    }
}
#endif
