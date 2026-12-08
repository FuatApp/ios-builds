// Einzige Datei mit SDK-Code. Sie zählt nur, wenn MURMELWERK_LEVELPLAY=true über levelplay.yml das
// Paket einbindet; CI-, Test- und Screenshot-Builds kennen das Modul IronSource nicht.
#if canImport(IronSource)
@preconcurrency import IronSource
import SwiftUI
import UIKit

/// LevelPlay 9.5.0 (SPM-Produkt UnityMediationSDK, Modul IronSource), Netzwerk ironSource Ads.
/// Pause = Interstitial nach gelöstem Level, Tipp = Rewarded auf Wunsch, Streifen = Banner 320×50.
@MainActor
final class Litfassmaschine: Plakatierer {
    private var pausenAnzeige: LPMInterstitialAd?
    private var tippAnzeige: LPMRewardedAd?
    private static let kinderangebot = false
    private let pausenOhr = PausenHorcher()
    private let tippOhr = TippHorcher()

    func anwerfen(schluessel: String, persoenlich: Bool, fertig: @escaping @MainActor (Bool) -> Void) {
        // Murmelwerk ist kein Kinderangebot. Alle Datenschutzsignale gehen vor der Initialisierung raus.
        LPMPrivacySettings.setCOPPA(Self.kinderangebot)
        einwilligen(persoenlich: persoenlich)
        let anfrage = LPMInitRequestBuilder(appKey: schluessel).build()
        LevelPlay.initWith(anfrage) { _, fehlschlag in
            let geklappt = fehlschlag == nil
            Task { @MainActor in fertig(geklappt) }
        }
    }

    /// Mit iOS-Erlaubnis Einwilligung an; ohne sie DSGVO-Einwilligung aus und CCPA „nicht verkaufen“.
    func einwilligen(persoenlich: Bool) {
        LPMPrivacySettings.setGDPRConsent(persoenlich)
        LPMPrivacySettings.setCCPA(!persoenlich)
    }

    func vorladen(pause pausenEinheit: String?, tipp tippEinheit: String?, bescheid: @escaping @MainActor () -> Void) {
        let melden: () -> Void = { Task { @MainActor in bescheid() } }
        if pausenAnzeige == nil, let pausenEinheit {
            let anzeige = LPMInterstitialAd(adUnitId: pausenEinheit)
            pausenOhr.geaendert = melden
            pausenOhr.nachladen = { [weak anzeige] in anzeige?.loadAd() }
            anzeige.setDelegate(pausenOhr)
            pausenAnzeige = anzeige
            anzeige.loadAd()
        }
        if tippAnzeige == nil, let tippEinheit {
            let anzeige = LPMRewardedAd(adUnitId: tippEinheit)
            tippOhr.geaendert = melden
            tippOhr.nachladen = { [weak anzeige] in anzeige?.loadAd() }
            anzeige.setDelegate(tippOhr)
            tippAnzeige = anzeige
            anzeige.loadAd()
        }
    }

    var pauseBereit: Bool { pausenAnzeige?.isAdReady() ?? false }
    var tippGeladen: Bool { tippAnzeige?.isAdReady() ?? false }

    func pauseZeigen(danach: @escaping @MainActor () -> Void) -> Bool {
        guard pauseBereit, let anzeige = pausenAnzeige, let buehne = Self.obersterController() else { return false }
        pausenOhr.beimSchliessen = { Task { @MainActor in danach() } }
        anzeige.showAd(viewController: buehne, placementName: nil)
        return true
    }

    func tippZeigen(ergebnis: @escaping @MainActor (Bool) -> Void) -> Bool {
        guard tippGeladen, let anzeige = tippAnzeige, let buehne = Self.obersterController() else { return false }
        tippOhr.erwarte { verdient in Task { @MainActor in ergebnis(verdient) } }
        anzeige.showAd(viewController: buehne, placementName: nil)
        return true
    }

    /// Der oberste sichtbare Controller des aktiven Fensters; LevelPlay legt das Vollbild darüber.
    private static func obersterController() -> UIViewController? {
        let fenster = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first
        var oben = fenster?.rootViewController
        while let darueber = oben?.presentedViewController { oben = darueber }
        return oben
    }
}

/// Lauscht dem Interstitial. Nach dem Schließen (oder einem Anzeigefehler) geht das Spiel weiter
/// und die nächste Pause wird geholt.
final class PausenHorcher: NSObject, LPMInterstitialAdDelegate {
    var geaendert: (() -> Void)?
    var nachladen: (() -> Void)?
    var beimSchliessen: (() -> Void)?

    func didLoadAd(with angaben: LPMAdInfo) { geaendert?() }
    func didFailToLoadAd(withAdUnitId kennung: String, error grund: Error) { geaendert?() }
    func didDisplayAd(with angaben: LPMAdInfo) {}
    func didFailToDisplayAd(with angaben: LPMAdInfo, error grund: Error) { abschliessen() }
    func didCloseAd(with angaben: LPMAdInfo) { abschliessen() }

    private func abschliessen() {
        let weiter = beimSchliessen
        beimSchliessen = nil
        weiter?()
        nachladen?()
        geaendert?()
    }
}

/// Lauscht dem Rewarded. Belohnung und Schließen kommen in beliebiger Folge; kommt die Belohnung
/// nach dem Schließen, wartet der Horcher noch kurz, bevor er „nicht verdient“ meldet.
final class TippHorcher: NSObject, LPMRewardedAdDelegate {
    var geaendert: (() -> Void)?
    var nachladen: (() -> Void)?
    private var antwort: ((Bool) -> Void)?
    private var belohnt = false
    private var zu = false

    func erwarte(_ antwort: @escaping (Bool) -> Void) {
        self.antwort = antwort
        belohnt = false
        zu = false
    }

    func didLoadAd(with angaben: LPMAdInfo) { geaendert?() }
    func didFailToLoadAd(withAdUnitId kennung: String, error grund: Error) { geaendert?() }
    func didDisplayAd(with angaben: LPMAdInfo) {}
    func didFailToDisplayAd(with angaben: LPMAdInfo, error grund: Error) { melden(verdient: false) }

    func didRewardAd(with angaben: LPMAdInfo, reward preis: LPMReward) {
        belohnt = true
        if zu { melden(verdient: true) }
    }

    func didCloseAd(with angaben: LPMAdInfo) {
        zu = true
        guard !belohnt else {
            melden(verdient: true)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.nachfristVorbei() }
    }

    private func nachfristVorbei() { melden(verdient: belohnt) }

    private func melden(verdient: Bool) {
        guard let offen = antwort else { return }
        antwort = nil
        offen(verdient)
        nachladen?()
        geaendert?()
    }
}

/// Banner-Fläche für SwiftUI. Geladen wird, sobald die Fläche in einem Fenster hängt.
struct LitfassPlakatwand: UIViewRepresentable {
    let einheit: String

    func makeUIView(context: Context) -> PlakatTraeger {
        PlakatTraeger(bannerKennung: einheit)
    }

    func updateUIView(_ traeger: PlakatTraeger, context: Context) {}

    static func dismantleUIView(_ traeger: PlakatTraeger, coordinator: ()) {
        traeger.abnehmen()
    }
}

final class PlakatTraeger: UIView {
    /// Standardgröße von `LPMAdSize.banner()`.
    static let mass = CGSize(width: 320, height: 50)

    private let bannerKennung: String
    private var plakat: LPMBannerAdView?

    init(bannerKennung: String) {
        self.bannerKennung = bannerKennung
        super.init(frame: CGRect(origin: .zero, size: Self.mass))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("PlakatTraeger entsteht nur im Code")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard plakat == nil, window != nil, let gastgeber else { return }
        let zuschnitt = LPMBannerAdViewConfigBuilder().set(adSize: LPMAdSize.banner()).build()
        let neu = LPMBannerAdView(adUnitId: bannerKennung, config: zuschnitt)
        neu.frame = CGRect(origin: .zero, size: Self.mass)
        addSubview(neu)
        plakat = neu
        neu.loadAd(with: gastgeber)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        plakat?.center = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    /// Erster Controller in der Responder-Kette; LevelPlay braucht ihn zum Präsentieren.
    private var gastgeber: UIViewController? {
        sequence(first: self as UIResponder, next: { $0.next })
            .first { $0 is UIViewController } as? UIViewController
    }

    func abnehmen() {
        plakat?.destroy()
        plakat?.removeFromSuperview()
        plakat = nil
    }
}
#endif
