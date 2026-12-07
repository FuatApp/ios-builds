// Nur im Release-Build vorhanden: LevelPlay wird über levelplay.yml verlinkt, wenn FINGRA_LEVELPLAY=true
// ist. CI und Screenshots bauen ohne SDK; dann entfällt diese Datei und die App bleibt werbefrei.
#if canImport(IronSource)
@preconcurrency import IronSource
import SwiftUI
import UIKit

/// Unity LevelPlay 9.5.0 (SPM-Produkt UnityMediationSDK, Swift-Modul IronSource).
/// Nur das Format Banner 320×50, Netzwerk ironSource Ads.
@MainActor
final class LevelPlayPlacard: PlacardService {
    func boot(key appKey: String, personalized tailored: Bool, finished done: @escaping @MainActor (Bool) -> Void) {
        // Datenschutz-Signale gehören laut LevelPlay-Doku vor die Initialisierung.
        // Fingra richtet sich an Erwachsene und Jugendliche, die Gebärden lernen, nicht an Kinder.
        LPMPrivacySettings.setCOPPA(false)
        pushAdPersonalization(tailored)
        let request = LPMInitRequestBuilder(appKey: appKey).build()
        LevelPlay.initWith(request) { _, error in
            let ok = (error == nil)
            Task { @MainActor in done(ok) }
        }
    }

    /// Personalisiert nur mit Ja am Bannerplatz UND ATT-Erlaubnis; sonst DSGVO nein, CCPA „nicht verkaufen“.
    func pushAdPersonalization(_ tailored: Bool) {
        LPMPrivacySettings.setGDPRConsent(tailored)
        LPMPrivacySettings.setCCPA(!tailored)
    }
}

/// SwiftUI-Hülle um einen kleinen Controller: LevelPlay braucht einen UIViewController als Presenter.
struct PlacardBannerHost: UIViewControllerRepresentable {
    let unit: String

    func makeUIViewController(context: Context) -> PlacardBannerController {
        PlacardBannerController(unit: unit)
    }

    func updateUIViewController(_ controller: PlacardBannerController, context: Context) {}

    static func dismantleUIViewController(_ controller: PlacardBannerController, coordinator: ()) {
        controller.tearDown()
    }
}

final class PlacardBannerController: UIViewController {
    private let unit: String
    private var banner: LPMBannerAdView?
    private var requested = false

    init(unit: String) {
        self.unit = unit
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) wird nicht unterstützt") }

    /// iOS 17+: läuft, wenn der Controller schon im Fenster hängt (der Presenter muss sichtbar sein).
    /// Das Banner wird beim ersten Erscheinen gebaut und genau einmal geladen.
    override func viewIsAppearing(_ isAnimated: Bool) {
        super.viewIsAppearing(isAnimated)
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
