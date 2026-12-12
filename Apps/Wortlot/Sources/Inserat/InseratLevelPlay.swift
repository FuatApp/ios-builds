// Nur im Release-Build mit WORTLOT_LEVELPLAY=true (levelplay.yml bindet das Paket ein).
// CI, Tests und Store-Bilder bauen ohne Modul IronSource; dann ist diese Datei leer.
#if canImport(IronSource)
@preconcurrency import IronSource
import SwiftUI
import UIKit

/// Unity LevelPlay 9.5.0, ausschließlich Banner.
@MainActor
final class InseratLevelPlay: InseratEngine {
    /// Wortlot richtet sich nicht an Kinder.
    static let aimedAtChildren = false

    func ignite(appKey: String, tailored personalised: Bool, ready: @escaping @MainActor (Bool) -> Void) {
        // Einwilligungen stehen fest, bevor das SDK startet.
        LPMPrivacySettings.setCOPPA(InseratLevelPlay.aimedAtChildren)
        LPMPrivacySettings.setGDPRConsent(personalised)
        LPMPrivacySettings.setCCPA(personalised == false)
        let opening = LPMInitRequestBuilder(appKey: appKey).build()
        LevelPlay.initWith(opening) { _, startError in
            let started = startError == nil
            Task { @MainActor in ready(started) }
        }
    }

    func strip(unit: String) -> AnyView {
        AnyView(InseratStripHost(slot: unit))
    }
}

/// SwiftUI-Hülle um die Banner-Ansicht des SDK.
struct InseratStripHost: UIViewRepresentable {
    let slot: String

    func makeUIView(context: Context) -> InseratStripView { InseratStripView(slot: slot) }
    func updateUIView(_ uiView: InseratStripView, context: Context) {}
    static func dismantleUIView(_ uiView: InseratStripView, coordinator: ()) { uiView.tearDown() }
}

final class InseratStripView: UIView {
    static let footprint = CGRect(x: 0, y: 0, width: 320, height: 50)
    private let slot: String
    private var sdkBanner: LPMBannerAdView?

    init(slot: String) {
        self.slot = slot
        super.init(frame: InseratStripView.footprint)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Wortlot erzeugt die Werbefläche nur im Code.") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, sdkBanner == nil, let host = owningController else { return }
        let shape = LPMBannerAdViewConfigBuilder().set(adSize: LPMAdSize.banner()).build()
        let lotStrip = LPMBannerAdView(adUnitId: slot, config: shape)
        lotStrip.frame = bounds
        lotStrip.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(lotStrip)
        sdkBanner = lotStrip
        lotStrip.loadAd(with: host)
    }

    private var owningController: UIViewController? {
        var climb: UIResponder? = self
        while let rung = climb {
            if let owner = rung as? UIViewController { return owner }
            climb = rung.next
        }
        return nil
    }

    func tearDown() {
        sdkBanner?.destroy()
        sdkBanner?.removeFromSuperview()
        sdkBanner = nil
    }
}
#endif
