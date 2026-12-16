#if canImport(IronSource)
@preconcurrency import IronSource
import SwiftUI
import UIKit

// Unity LevelPlay 9.5.0 (SPM-Produkt UnityMediationSDK, Modul IronSource), nur im Release verlinkt
// (levelplay.yml). Einziges Format: Banner 320×50. Einziges Netz: ironSource Ads (Bidding).
// An das SDK gehen nur App-Schlüssel und das Freigabe-Signal aus iOS, keine Inhalte der App.

@MainActor
final class LevelPlayAnbindung: Werbenetz {
    func starten(appSchluessel: String, zugeschnitten: Bool) async -> Bool {
        // Datenschutz-Signale vor der Initialisierung setzen. Keine Kinder-App (COPPA aus).
        LPMPrivacySettings.setCOPPA(false)
        einwilligungSetzen(zugeschnitten: zugeschnitten)
        let anfrage = LPMInitRequestBuilder(appKey: appSchluessel).build()
        return await withCheckedContinuation { (fortsetzung: CheckedContinuation<Bool, Never>) in
            // @Sendable: das SDK ruft auf einem beliebigen Thread zurück (Swift-6-Isolationsprüfung).
            LevelPlay.initWith(anfrage) { @Sendable _, fehler in
                fortsetzung.resume(returning: fehler == nil)
            }
        }
    }

    /// DSGVO-Einwilligung nur, wenn iOS die Werbe-ID freigegeben hat; sonst gilt nach CCPA „nicht verkaufen“.
    func einwilligungSetzen(zugeschnitten: Bool) {
        LPMPrivacySettings.setGDPRConsent(zugeschnitten)
        LPMPrivacySettings.setCCPA(!zugeschnitten)
    }
}

/// Banner-Fläche für SwiftUI. Der Träger-Controller ist zugleich Presenter des Banners.
struct LevelPlayBannerFlaeche: UIViewControllerRepresentable {
    let einheit: String

    func makeUIViewController(context: Context) -> BannerTraeger {
        BannerTraeger(einheit: einheit)
    }

    func updateUIViewController(_ traeger: BannerTraeger, context: Context) {}

    static func dismantleUIViewController(_ traeger: BannerTraeger, coordinator: ()) {
        traeger.abbauen()
    }
}

final class BannerTraeger: UIViewController {
    private let einheit: String
    private var anzeige: LPMBannerAdView?
    private var geladen = false

    init(einheit: String) {
        self.einheit = einheit
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if anzeige == nil { aufbauen() }
        guard !geladen, let anzeige else { return }
        geladen = true
        anzeige.loadAd(with: self)
    }

    private func aufbauen() {
        let konfiguration = LPMBannerAdViewConfigBuilder()
            .set(adSize: LPMAdSize.banner())
            .build()
        let banner = LPMBannerAdView(adUnitId: einheit, config: konfiguration)
        banner.frame = CGRect(x: 0, y: 0, width: 320, height: 50)
        banner.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin, .flexibleTopMargin, .flexibleBottomMargin]
        banner.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        view.addSubview(banner)
        anzeige = banner
    }

    func abbauen() {
        anzeige?.destroy()
        anzeige?.removeFromSuperview()
        anzeige = nil
    }
}
#endif
