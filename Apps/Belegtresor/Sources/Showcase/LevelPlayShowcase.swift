#if canImport(IronSource)
@preconcurrency import IronSource
import SwiftUI
import UIKit

/// Unity LevelPlay 9.5.0 (SPM-Produkt UnityMediationSDK, Swift-Modul IronSource).
/// Nur ein Banner 320×50, aktives Netzwerk nur ironSource Ads. Das SDK erhält keine App-Daten,
/// nur appKey, Banner-ID und die Datenschutz-Signale.
/// Nur im Release-Build vorhanden (BELEGTRESOR_ADS_SDK=true, ads-sdk.yml).
@MainActor
final class LevelPlayShowcase: ShowcaseSDK {
    func boot(appKey: String, personalised: Bool) async -> Bool {
        // Datenschutz-Signale vor der Initialisierung. Belegtresor ist keine Kinder-App.
        LPMPrivacySettings.setCOPPA(false)
        applyPrivacy(personalised: personalised)
        let request = LPMInitRequestBuilder(appKey: appKey).build()
        return await withCheckedContinuation { (finished: CheckedContinuation<Bool, Never>) in
            // @Sendable: das SDK darf den Abschluss auf einem beliebigen Thread melden
            // (sonst prüft Swift 6 zur Laufzeit den Main Actor und stürzt ab).
            LevelPlay.initWith(request) { @Sendable _, error in
                finished.resume(returning: error == nil)
            }
        }
    }

    /// DSGVO-Einwilligung nur, wenn iOS die Werbe-ID freigegeben hat; sonst zusätzlich
    /// CCPA „nicht verkaufen“.
    func applyPrivacy(personalised: Bool) {
        LPMPrivacySettings.setGDPRConsent(personalised)
        LPMPrivacySettings.setCCPA(!personalised)
    }
}

/// SwiftUI-Hülle für das Banner. Der Controller lädt das Banner erst, wenn er sichtbar ist,
/// und gibt es beim Verlassen der Ansicht wieder frei.
struct VaultBannerView: UIViewControllerRepresentable {
    let bannerID: String

    func makeUIViewController(context: Context) -> VaultBannerController {
        VaultBannerController(bannerID: bannerID)
    }

    func updateUIViewController(_ controller: VaultBannerController, context: Context) {}

    static func dismantleUIViewController(_ controller: VaultBannerController, coordinator: ()) {
        controller.release()
    }
}

final class VaultBannerController: UIViewController {
    private let bannerID: String
    private var adView: LPMBannerAdView?
    private var loaded = false

    init(bannerID: String) {
        self.bannerID = bannerID
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) wird nicht unterstützt") }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !loaded else { return }
        loaded = true
        let config = LPMBannerAdViewConfigBuilder()
            .set(adSize: LPMAdSize.banner())
            .build()
        let banner = LPMBannerAdView(adUnitId: bannerID, config: config)
        banner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(banner)
        NSLayoutConstraint.activate([
            banner.widthAnchor.constraint(equalToConstant: 320),
            banner.heightAnchor.constraint(equalToConstant: 50),
            banner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            banner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
        adView = banner
        banner.loadAd(with: self)
    }

    func release() {
        adView?.destroy()
        adView?.removeFromSuperview()
        adView = nil
    }
}
#endif
