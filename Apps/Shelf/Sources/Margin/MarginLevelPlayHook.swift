#if canImport(IronSource)
@preconcurrency import IronSource
import SwiftUI
import UIKit

/// Unity LevelPlay 9.5.0 (SPM-Produkt UnityMediationSDK, Swift-Modul IronSource).
/// Shelf nutzt nur das Banner 320×50 und nur ironSource Ads als Netzwerk.
@MainActor
final class MarginLevelPlayHook: MarginNetwork {
    func launch(appKey: String, personalized: Bool, completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        // Datenschutz-Signale laut LevelPlay-Doku vor der Initialisierung setzen. Shelf ist keine Kinder-App.
        LPMPrivacySettings.setCOPPA(false)
        applyPersonalization(personalized)
        let request = LPMInitRequestBuilder(appKey: appKey).build()
        // Der Rückruf kann auf einem beliebigen Thread kommen: ausdrücklich @Sendable, Ergebnis auf den MainActor.
        LevelPlay.initWith(request) { @Sendable _, error in
            let succeeded = error == nil
            Task { @MainActor in completion(succeeded) }
        }
    }

    /// DSGVO-Einwilligung nur, wenn iOS die Werbe-ID freigegeben hat; sonst gilt für CCPA „nicht verkaufen“.
    func applyPersonalization(_ personalized: Bool) {
        LPMPrivacySettings.setGDPRConsent(personalized)
        LPMPrivacySettings.setCCPA(!personalized)
    }
}

/// SwiftUI-Hülle um das Banner. Der eigene ViewController ist zugleich der Presenter für Klicks.
struct MarginBannerHost: UIViewControllerRepresentable {
    let adUnitID: String

    func makeUIViewController(context: Context) -> ShelfBannerHost {
        ShelfBannerHost(adUnitID: adUnitID)
    }

    func updateUIViewController(_ host: ShelfBannerHost, context: Context) {}

    static func dismantleUIViewController(_ host: ShelfBannerHost, coordinator: ()) {
        host.release()
    }
}

final class ShelfBannerHost: UIViewController {
    private let adUnitID: String
    private var bannerView: LPMBannerAdView?
    private var didRequest = false

    init(adUnitID: String) {
        self.adUnitID = adUnitID
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("ShelfBannerHost is code-only") }

    override func loadView() {
        let container = UIView()
        container.backgroundColor = .clear
        let config = LPMBannerAdViewConfigBuilder().set(adSize: LPMAdSize.banner()).build()
        let ad = LPMBannerAdView(adUnitId: adUnitID, config: config)
        ad.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(ad)
        NSLayoutConstraint.activate([
            ad.widthAnchor.constraint(equalToConstant: 320),
            ad.heightAnchor.constraint(equalToConstant: 50),
            ad.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            ad.centerYAnchor.constraint(equalTo: container.centerYAnchor),
        ])
        bannerView = ad
        view = container
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Nur einmal laden; LevelPlay erneuert das Banner selbst (Refresh-Rate im Dashboard).
        guard !didRequest, let bannerView else { return }
        didRequest = true
        bannerView.loadAd(with: self)
    }

    func release() {
        bannerView?.destroy()
        bannerView?.removeFromSuperview()
        bannerView = nil
    }
}
#endif
