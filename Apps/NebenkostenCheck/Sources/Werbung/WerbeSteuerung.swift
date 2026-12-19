import Foundation
import Observation

/// Verbindung zum Werbe-SDK. Echte Umsetzung: `LevelPlayAnbindung` (nur wenn LevelPlay im Build ist).
/// Bewusst schmal: Es gehen nur der App-Schlüssel und das Freigabe-Signal (iOS) hinein,
/// nie Abrechnungen, Beträge, Adressen, Scans oder sonstige Inhalte.
@MainActor
protocol Werbenetz: AnyObject {
    func starten(appSchluessel: String, zugeschnitten: Bool) async -> Bool
    func einwilligungSetzen(zugeschnitten: Bool)
}

/// Hält den Zustand des einen Werbeplatzes. Ablauf:
/// 1. `kaeufeGeprueft(vollversion:)` nach `SubscriptionManager.refresh()`; vorher bleibt alles leer.
/// 2. Gratisnutzer: `beimStartFragen` löst beim ersten aktiven Start sofort den iOS-Dialog aus (Build 7).
///    Nur falls das nicht greifen konnte, steht am Platz die Aufklärung mit genau einem Knopf („Weiter“).
/// 3. Danach bzw. nach „Weiter“ fragt iOS per App-Tracking-Transparenz, falls iOS noch nicht gefragt hat.
///    Zugeschnitten nur bei Freigabe durch iOS. Erst danach startet das SDK einmal; scheitert es,
///    bleibt der Platz bis zum nächsten App-Start leer, ohne Wiederholungsschleife.
/// 4. Abo oder Wiederherstellen: Platz sofort leer; beim nächsten Start wird das SDK nie initialisiert.
@MainActor
@Observable
final class WerbeSteuerung {
    /// Was die Werbefläche gerade zeigen soll.
    enum Anzeige: Equatable {
        case nichts
        case aufklaerung
        /// SDK startet noch: Platz reserviert, aber leer.
        case reserviert
        case banner(einheit: String)
        case attrappe
    }

    static let aufklaerungSchluessel = "nk.werbung.aufklaerungGelesen"

    private(set) var anzeige: Anzeige = .nichts
    private(set) var lage: WerbeLage

    let einrichtung: Werbeeinrichtung?
    private let vollversionErzwungen: Bool
    private let speicher: UserDefaults
    private let netz: Werbenetz?
    private let freigabeLesen: @MainActor () -> WerbeIDFreigabe
    private let trackingAnfragen: @MainActor () async -> Void

    @ObservationIgnored private var sdkStartet = false
    @ObservationIgnored private(set) var sdkLaeuft = false
    @ObservationIgnored private var sdkGescheitert = false
    /// Zahl der Startversuche (für Tests: Käufer → 0, Fehlstart → genau 1).
    @ObservationIgnored private(set) var startVersuche = 0

    init(einrichtung: Werbeeinrichtung?,
         automation: Bool,
         attrappe: Bool,
         vollversionErzwungen: Bool,
         speicher: UserDefaults,
         netz: Werbenetz?,
         freigabeLesen: @escaping @MainActor () -> WerbeIDFreigabe,
         trackingAnfragen: @escaping @MainActor () async -> Void) {
        self.einrichtung = einrichtung
        self.vollversionErzwungen = vollversionErzwungen
        self.speicher = speicher
        self.netz = netz
        self.freigabeLesen = freigabeLesen
        self.trackingAnfragen = trackingAnfragen
        var lage = WerbeLage()
        lage.automation = automation
        lage.attrappe = automation && attrappe
        lage.eingerichtet = einrichtung != nil
        lage.sdkImBuild = netz != nil
        lage.vollversion = vollversionErzwungen
        lage.aufklaerungGelesen = speicher.bool(forKey: Self.aufklaerungSchluessel)
        lage.freigabe = freigabeLesen()
        self.lage = lage
    }

    var freigabe: WerbeIDFreigabe { lage.freigabe }
    var einstellungSichtbar: Bool { WerbeRegel.einstellungSichtbar(lage) }

    // MARK: Eingänge

    /// Einmal nach der ersten Kaufprüfung aufrufen. Erst ab hier kann Werbung erscheinen.
    func kaeufeGeprueft(vollversion: Bool) async {
        lage.kaeufeGeprueft = true
        lage.vollversion = vollversion || vollversionErzwungen
        await neuBewerten()
    }

    /// Bei jeder Änderung des Abo-Status (Kauf, Wiederherstellen, Ablauf).
    func aboGeaendert(vollversion: Bool) async {
        lage.vollversion = vollversion || vollversionErzwungen
        await neuBewerten()
    }

    /// Ab Build 7 (App Review 19.12.2026, 2.1: ATT-Dialog nicht gefunden): Beim ersten Start einer
    /// Gratisversion fragt iOS sofort, ohne Umweg über den Wissen-Reiter. Nur wenn die App aktiv
    /// ist (sonst zeigt iOS den Dialog nicht), nie unter Automation, nie für Abonnenten, nur solange
    /// die Aufklärung noch offen ist. Das SDK startet weiter erst nach der iOS-Antwort.
    func beimStartFragen(appAktiv: Bool) async {
        guard appAktiv, !lage.automation, WerbeRegel.platz(lage) == .aufklaerung else { return }
        await aufklaerungAbschliessen()
    }

    /// Einziger Knopf der Aufklärung am Werbeplatz („Weiter“). Danach fragt iOS selbst, falls
    /// noch offen. Es gibt in der App keinen Weg, den iOS-Dialog zu überspringen.
    func aufklaerungAbschliessen() async {
        guard WerbeRegel.platz(lage) != .keiner else { return }
        lage.aufklaerungGelesen = true
        speicher.set(true, forKey: Self.aufklaerungSchluessel)
        if WerbeRegel.systemDialogFaellig(lage) {
            await trackingAnfragen()
            // iOS hat den Dialog still nicht gezeigt (Stand bleibt „ungefragt“, z. B. App nicht aktiv):
            // nicht als erledigt merken, kein SDK-Start; beim nächsten Aktivwerden fragt iOS erneut.
            if !lage.automation, freigabeLesen() == .ungefragt {
                lage.aufklaerungGelesen = false
                speicher.removeObject(forKey: Self.aufklaerungSchluessel)
                await neuBewerten()
                return
            }
        }
        freigabeAbgleichen()
        await neuBewerten()
    }

    /// App wieder aktiv: Die Freigabe kann in den iOS-Einstellungen geändert worden sein.
    /// Ein laufendes SDK bekommt den neuen Stand sofort.
    func freigabeAbgleichen() {
        let jetzt = freigabeLesen()
        guard jetzt != lage.freigabe else { return }
        lage.freigabe = jetzt
        if sdkLaeuft { netz?.einwilligungSetzen(zugeschnitten: WerbeRegel.zugeschnittenErlaubt(jetzt)) }
    }

    // MARK: Ablauf

    private func neuBewerten() async {
        switch WerbeRegel.platz(lage) {
        case .keiner:
            anzeige = .nichts
        case .aufklaerung:
            anzeige = .aufklaerung
        case .attrappe:
            anzeige = .attrappe
        case .banner:
            await bannerVorbereiten()
        }
    }

    private func bannerVorbereiten() async {
        guard let einrichtung else { anzeige = .nichts; return }
        if sdkLaeuft { anzeige = .banner(einheit: einrichtung.bannerEinheit); return }
        if sdkGescheitert { anzeige = .nichts; return }
        anzeige = .reserviert
        guard !sdkStartet, let netz, WerbeRegel.sdkDarfStarten(lage) else { return }
        sdkStartet = true
        startVersuche += 1
        let zugeschnitten = WerbeRegel.zugeschnittenErlaubt(lage.freigabe)
        let ok = await netz.starten(appSchluessel: einrichtung.appSchluessel, zugeschnitten: zugeschnitten)
        sdkStartet = false
        sdkLaeuft = ok
        sdkGescheitert = !ok
        // Freigabe kann sich während des Starts geändert haben: dem SDK den aktuellen Stand geben.
        if ok, WerbeRegel.zugeschnittenErlaubt(lage.freigabe) != zugeschnitten {
            netz.einwilligungSetzen(zugeschnitten: WerbeRegel.zugeschnittenErlaubt(lage.freigabe))
        }
        // Während des Starts kann ein Abo dazugekommen sein: Lage neu lesen statt blind anzeigen.
        switch WerbeRegel.platz(lage) {
        case .banner where ok:
            anzeige = .banner(einheit: einrichtung.bannerEinheit)
        case .banner, .keiner:
            anzeige = .nichts
        case .aufklaerung:
            anzeige = .aufklaerung
        case .attrappe:
            anzeige = .attrappe
        }
    }
}
