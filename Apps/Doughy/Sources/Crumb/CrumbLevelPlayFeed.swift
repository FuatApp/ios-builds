#if canImport(IronSource)
// Das SDK ist nicht fuer Swift-6-Concurrency annotiert: Sendable-Hinweise daraus nur als Warnung.
@preconcurrency import IronSource
import SwiftUI
import UIKit

/// Unity LevelPlay 9.5.0 (SPM-Produkt UnityMediationSDK, Modul IronSource). Nur dieses eine Banner,
/// nur das Netzwerk ironSource Ads. Existiert nur im Release-Build (DOUGHY_LEVELPLAY=true).
@MainActor
final class CrumbLevelPlayFeed: CrumbBackend {
    func boot(appKey: String, personal: Bool) async -> Bool {
        // Doughy ist keine Kinder-App. Datenschutz-Signale gehen laut LevelPlay-Doku vor die Initialisierung.
        LPMPrivacySettings.setCOPPA(false)
        updateConsent(personal: personal)
        let request = LPMInitRequestBuilder(appKey: appKey).build()
        return await withCheckedContinuation { continuation in
            // @Sendable: das SDK ruft zurueck, auf welchem Thread es will (sonst Swift-6-Isolationsfalle).
            LevelPlay.initWith(request) { @Sendable _, error in
                continuation.resume(returning: error == nil)
            }
        }
    }

    /// Passende Werbung (ATT „Erlauben" und nicht in den Einstellungen abgeschaltet) = DSGVO-Einwilligung.
    /// Sonst gilt nach CCPA „nicht verkaufen".
    func updateConsent(personal: Bool) {
        LPMPrivacySettings.setGDPRConsent(personal)
        LPMPrivacySettings.setCCPA(!personal)
    }
}

/// Das Banner als SwiftUI-View. Die Trägerview lädt die Anzeige, sobald sie in einem Fenster hängt,
/// und nimmt dafür den obersten sichtbaren Controller dieses Fensters.
struct LevelPlayStrip: UIViewRepresentable {
    let unit: String

    func makeUIView(context: Context) -> StripHost {
        StripHost(unit: unit)
    }

    func updateUIView(_ host: StripHost, context: Context) {}

    static func dismantleUIView(_ host: StripHost, coordinator: ()) {
        host.release()
    }
}

final class StripHost: UIView {
    private let unit: String
    private var bannerView: LPMBannerAdView?

    init(unit: String) {
        self.unit = unit
        super.init(frame: CGRect(x: 0, y: 0, width: 320, height: 50))
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Nur per Code") }

    override var intrinsicContentSize: CGSize { CGSize(width: 320, height: 50) }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard bannerView == nil, let presenter = window?.rootViewController?.frontmost else { return }
        let config = LPMBannerAdViewConfigBuilder()
            .set(adSize: LPMAdSize.banner())
            .build()
        let ad = LPMBannerAdView(adUnitId: unit, config: config)
        ad.frame = bounds
        ad.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(ad)
        bannerView = ad
        ad.loadAd(with: presenter)
    }

    func release() {
        bannerView?.destroy()
        bannerView?.removeFromSuperview()
        bannerView = nil
    }
}

private extension UIViewController {
    /// Oberster präsentierter Controller (falls gerade ein Sheet offen ist).
    var frontmost: UIViewController {
        presentedViewController?.frontmost ?? self
    }
}
#endif
