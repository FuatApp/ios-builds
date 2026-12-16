#if canImport(IronSource)
@preconcurrency import IronSource
import SwiftUI
import UIKit

// Nur im Release-Build vorhanden (LevelPlay wird über levelplay.yml nur bei SIDELEDGER_LEVELPLAY=true
// verlinkt). Unity LevelPlay 9.5.0, SPM-Produkt UnityMediationSDK, Swift-Modul IronSource.
// Einziges Format: Banner 320×50. Einziges Netzwerk: ironSource Ads (Bidding).

@MainActor
final class LedgerLevelPlayLink: AdSDKBridge {
    func boot(appKey: String, personalized: Bool) async -> Bool {
        // Signale laut LevelPlay-Doku vor der Initialisierung setzen. SideLedger ist keine Kinder-App.
        LPMPrivacySettings.setCOPPA(false)
        applyPersonalization(personalized)
        let request = LPMInitRequestBuilder(appKey: appKey).build()
        let once = ResumeOnce()
        return await withCheckedContinuation { continuation in
            // @Sendable: LevelPlay darf den Abschluss auf einem beliebigen Thread melden; ohne die
            // Markierung prüft Swift 6 zur Laufzeit den Main Actor und beendet die App.
            LevelPlay.initWith(request) { @Sendable _, error in
                if once.claim() { continuation.resume(returning: error == nil) }
            }
        }
    }

    /// DSGVO-Einwilligung nur, wenn iOS die Werbe-ID freigegeben hat; sonst gilt nach CCPA „nicht verkaufen".
    func applyPersonalization(_ personalized: Bool) {
        LPMPrivacySettings.setGDPRConsent(personalized)
        LPMPrivacySettings.setCCPA(!personalized)
    }
}

/// Schützt die Continuation, falls das SDK seinen Abschluss doppelt meldet.
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var used = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if used { return false }
        used = true
        return true
    }
}

/// SwiftUI-Hülle für ein LevelPlay-Banner. Der eigene Controller ist zugleich der
/// Presenter für Klicks auf die Anzeige.
struct LedgerBannerHost: UIViewControllerRepresentable {
    let bannerUnit: String

    func makeUIViewController(context: Context) -> LedgerBannerController {
        LedgerBannerController(bannerUnit: bannerUnit)
    }

    func updateUIViewController(_ controller: LedgerBannerController, context: Context) {}

    static func dismantleUIViewController(_ controller: LedgerBannerController, coordinator: ()) {
        controller.releaseBanner()
    }
}

final class LedgerBannerController: UIViewController {
    private let bannerUnit: String
    private var adView: LPMBannerAdView?
    private var didRequest = false

    init(bannerUnit: String) {
        self.bannerUnit = bannerUnit
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) wird nicht unterstützt") }

    override func loadView() {
        let container = UIView()
        container.backgroundColor = .clear
        let config = LPMBannerAdViewConfigBuilder().set(adSize: LPMAdSize.banner()).build()
        let ad = LPMBannerAdView(adUnitId: bannerUnit, config: config)
        ad.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(ad)
        NSLayoutConstraint.activate([
            ad.widthAnchor.constraint(equalToConstant: 320),
            ad.heightAnchor.constraint(equalToConstant: 50),
            ad.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            ad.centerYAnchor.constraint(equalTo: container.centerYAnchor),
        ])
        adView = ad
        view = container
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Erst laden, wenn der Platz wirklich auf dem Bildschirm ist, und nur ein einziges Mal.
        guard !didRequest, let adView else { return }
        didRequest = true
        adView.loadAd(with: self)
    }

    func releaseBanner() {
        adView?.destroy()
        adView?.removeFromSuperview()
        adView = nil
    }
}
#endif
