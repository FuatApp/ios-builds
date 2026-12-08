// Gibt es nur, wenn KREMPEL_LEVELPLAY=true das Paket über levelplay.yml einbindet (Release-Build).
// CI- und Screenshot-Builds kennen das Modul IronSource nicht; dann fällt diese Datei ganz weg.
#if canImport(IronSource)
@preconcurrency import IronSource
import SwiftUI
import UIKit

/// Stimme des Marktschreiers: Unity LevelPlay 9.5.0 (SPM-Produkt UnityMediationSDK, Modul IronSource),
/// einziges Netzwerk ironSource Ads. Drei Formate: Aushang 320×50, Pause nach dem Lauf, Clip beim Nachfüllen.
/// Aufrufe nach docs.unity.com/grow/levelplay/sdk/ios (LPMInterstitialAd, LPMRewardedAd, LPMBannerAdView).
@MainActor
final class LevelPlayCrier {
    private var pause: LPMInterstitialAd?
    private var clip: LPMRewardedAd?
    private let pauseEar = PauseEar()
    private let clipEar = ClipEar()

    /// Bündelt die Funktionen für `Crier`. Hält sich selbst über die Closures am Leben.
    func wire() -> CrierWire {
        CrierWire(
            boot: { key, personal, up in self.boot(key: key, personal: personal, up: up) },
            consent: { personal in LevelPlayCrier.signal(personal) },
            preload: { pauseUnit, clipUnit, ping in self.preload(pauseUnit: pauseUnit, clipUnit: clipUnit, ping: ping) },
            breakLoaded: { self.pause?.isAdReady() == true },
            clipLoaded: { self.clip?.isAdReady() == true },
            playBreak: { after in self.runPause(after: after) },
            playClip: { verdict in self.runClip(verdict: verdict) })
    }

    private func boot(key: String, personal: Bool, up: @escaping @MainActor (Bool) -> Void) {
        // Krempel richtet sich nicht an Kinder. Datenschutz-Signale gehen vor dem Init raus (Doku).
        let childDirected = false
        LPMPrivacySettings.setCOPPA(childDirected)
        Self.signal(personal)
        LevelPlay.initWith(LPMInitRequestBuilder(appKey: key).build()) { _, problem in
            let fine = problem == nil
            Task { @MainActor in up(fine) }
        }
    }

    /// Zuschnitt nur mit iOS-Erlaubnis; ohne sie DSGVO-Einwilligung aus und CCPA „nicht verkaufen“.
    private static func signal(_ fitToPlayer: Bool) {
        LPMPrivacySettings.setGDPRConsent(fitToPlayer)
        LPMPrivacySettings.setCCPA(fitToPlayer == false)
    }

    private func preload(pauseUnit: String?, clipUnit: String?, ping: @escaping @MainActor () -> Void) {
        let nudge: () -> Void = { Task { @MainActor in ping() } }
        if pause == nil, let pauseUnit {
            let fresh = LPMInterstitialAd(adUnitId: pauseUnit)
            pauseEar.nudge = nudge
            pauseEar.refill = { [weak fresh] in fresh?.loadAd() }
            fresh.setDelegate(pauseEar)
            fresh.loadAd()
            pause = fresh
        }
        if clip == nil, let clipUnit {
            let fresh = LPMRewardedAd(adUnitId: clipUnit)
            clipEar.nudge = nudge
            clipEar.refill = { [weak fresh] in fresh?.loadAd() }
            fresh.setDelegate(clipEar)
            fresh.loadAd()
            clip = fresh
        }
    }

    private func runPause(after: @escaping @MainActor () -> Void) -> Bool {
        guard let pause, pause.isAdReady(), let stage = Self.stage() else { return false }
        pauseEar.afterClose = { Task { @MainActor in after() } }
        pause.showAd(viewController: stage, placementName: nil)
        return true
    }

    private func runClip(verdict: @escaping @MainActor (Bool) -> Void) -> Bool {
        guard let clip, clip.isAdReady(), let stage = Self.stage() else { return false }
        clipEar.expect { earned in Task { @MainActor in verdict(earned) } }
        clip.showAd(viewController: stage, placementName: nil)
        return true
    }

    /// Vorderster Controller des Hauptfensters; LevelPlay legt das Vollbild darüber.
    private static func stage() -> UIViewController? {
        let windowScenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let main = windowScenes.compactMap { $0.keyWindow }.first ?? windowScenes.first?.windows.first
        return frontmost(main?.rootViewController)
    }

    private static func frontmost(_ controller: UIViewController?) -> UIViewController? {
        guard let above = controller?.presentedViewController else { return controller }
        return frontmost(above)
    }
}

/// Hört der Pause zu. Jedes Format hat laut Doku seinen eigenen Delegate.
final class PauseEar: NSObject, LPMInterstitialAdDelegate {
    var nudge: (() -> Void)?
    var refill: (() -> Void)?
    var afterClose: (() -> Void)?

    func didLoadAd(with info: LPMAdInfo) { nudge?() }
    func didFailToLoadAd(withAdUnitId unit: String, error failure: Error) { nudge?() }
    func didChangeAdInfo(_ info: LPMAdInfo) {}
    func didDisplayAd(with info: LPMAdInfo) {}
    func didClickAd(with info: LPMAdInfo) {}
    func didFailToDisplayAd(with info: LPMAdInfo, error failure: Error) { wrapUp() }
    func didCloseAd(with info: LPMAdInfo) { wrapUp() }

    /// Spiel freigeben, dann die nächste Pause holen.
    private func wrapUp() {
        let release = afterClose
        afterClose = nil
        release?()
        refill?()
        nudge?()
    }
}

/// Hört dem Clip zu. Belohnung und Schließen kommen in beliebiger Reihenfolge; trifft die Belohnung
/// erst nach dem Schließen ein, wartet der Clip noch anderthalb Sekunden auf sie.
final class ClipEar: NSObject, LPMRewardedAdDelegate {
    var nudge: (() -> Void)?
    var refill: (() -> Void)?
    private var verdict: ((Bool) -> Void)?
    private var paid = false
    private var shut = false

    func expect(_ verdict: @escaping (Bool) -> Void) {
        self.verdict = verdict
        paid = false
        shut = false
    }

    func didLoadAd(with info: LPMAdInfo) { nudge?() }
    func didFailToLoadAd(withAdUnitId unit: String, error failure: Error) { nudge?() }
    func didChangeAdInfo(_ info: LPMAdInfo) {}
    func didDisplayAd(with info: LPMAdInfo) {}
    func didClickAd(with info: LPMAdInfo) {}
    func didFailToDisplayAd(with info: LPMAdInfo, error failure: Error) { conclude(false) }

    func didRewardAd(with info: LPMAdInfo, reward prize: LPMReward) {
        paid = true
        if shut { conclude(true) }
    }

    func didCloseAd(with info: LPMAdInfo) {
        shut = true
        if paid { return conclude(true) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            if let self { self.conclude(self.paid) }
        }
    }

    private func conclude(_ earned: Bool) {
        guard let verdict else { return }
        self.verdict = nil
        verdict(earned)
        refill?()
        nudge?()
    }
}

/// Aushang als UIKit-Fläche: das Banner wird geladen, sobald die Fläche im Fenster hängt.
struct CrierBillCanvas: UIViewRepresentable {
    let unit: String

    func makeUIView(context: Context) -> BillPaste { BillPaste(adUnit: unit) }

    func updateUIView(_ paste: BillPaste, context: Context) {}

    static func dismantleUIView(_ paste: BillPaste, coordinator: ()) { paste.peelOff() }
}

final class BillPaste: UIView {
    /// Standard-Banner 320×50 (LevelPlay `LPMAdSize.banner()`).
    static let billSize = CGSize(width: 320, height: 50)

    private let adUnit: String
    private var poster: LPMBannerAdView?

    init(adUnit: String) {
        self.adUnit = adUnit
        super.init(frame: CGRect(origin: .zero, size: Self.billSize))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { return nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, poster == nil, let owner = owningController() else { return }
        let format = LPMBannerAdViewConfigBuilder().set(adSize: LPMAdSize.banner()).build()
        let fresh = LPMBannerAdView(adUnitId: adUnit, config: format)
        fresh.frame = CGRect(origin: .zero, size: Self.billSize)
        addSubview(fresh)
        poster = fresh
        fresh.loadAd(with: owner)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        poster?.center = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    /// Nächster Controller in der Responder-Kette (der SwiftUI-Host); LevelPlay braucht ihn als Presenter.
    private func owningController() -> UIViewController? {
        var link: UIResponder? = next
        while let current = link {
            if let controller = current as? UIViewController { return controller }
            link = current.next
        }
        return nil
    }

    func peelOff() {
        poster?.destroy()
        poster?.removeFromSuperview()
        poster = nil
    }
}
#endif
