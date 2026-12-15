#if canImport(IronSource)
@preconcurrency import IronSource
import SwiftUI
import UIKit

/// Unity LevelPlay 9.5.0 (SPM-Produkt UnityMediationSDK, Swift-Modul IronSource).
/// Nur im Release gelinkt (ads-sdk.yml). Nur Banner 320×50, Netzwerk ironSource Ads.
/// Übergeben werden ausschließlich appKey und Datenschutz-Flags — keine App-Daten.
@MainActor
final class LevelPlayJettySource: JettyAdSource {
    private var booted = false

    func start(key: String, matched: Bool) async -> Bool {
        if booted { return true }
        // Datenschutz-Signale vor der Initialisierung setzen. Fangbuch ist keine Kinder-App.
        LPMPrivacySettings.setCOPPA(false)
        updateSignals(matched: matched)
        let request = LPMInitRequestBuilder(appKey: key).build()
        let ok = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            // @Sendable: der Callback kann von einem Hintergrund-Thread kommen; ohne die Markierung
            // würde Swift 6 ihn dem MainActor zuordnen und zur Laufzeit abbrechen.
            LevelPlay.initWith(request) { @Sendable _, error in
                done.resume(returning: error == nil)
            }
        }
        booted = ok
        return ok
    }

    /// Einwilligung für passende Werbung nur, wenn iOS (ATT) „erlaubt“ meldet;
    /// sonst gilt für CCPA „nicht verkaufen“.
    func updateSignals(matched: Bool) {
        LPMPrivacySettings.setGDPRConsent(matched)
        LPMPrivacySettings.setCCPA(!matched)
    }
}

/// Banner-Fläche. Der eigene ViewController ist zugleich Presenter für `loadAd`.
struct JettyBannerCanvas: UIViewControllerRepresentable {
    let unitID: String

    func makeUIViewController(context: Context) -> JettyBannerViewController {
        JettyBannerViewController(unitID: unitID)
    }

    func updateUIViewController(_ controller: JettyBannerViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: JettyBannerViewController, coordinator: ()) {
        controller.release()
    }
}

final class JettyBannerViewController: UIViewController {
    private let unitID: String
    private var adView: LPMBannerAdView?
    private var loadRequested = false

    init(unitID: String) {
        self.unitID = unitID
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        let settings = LPMBannerAdViewConfigBuilder()
            .set(adSize: LPMAdSize.banner())
            .build()
        let banner = LPMBannerAdView(adUnitId: unitID, config: settings)
        banner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(banner)
        NSLayoutConstraint.activate([
            banner.widthAnchor.constraint(equalToConstant: 320),
            banner.heightAnchor.constraint(equalToConstant: 50),
            banner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            banner.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        adView = banner
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !loadRequested, let adView else { return }
        loadRequested = true
        adView.loadAd(with: self)
    }

    func release() {
        adView?.destroy()
        adView?.removeFromSuperview()
        adView = nil
    }
}
#endif
