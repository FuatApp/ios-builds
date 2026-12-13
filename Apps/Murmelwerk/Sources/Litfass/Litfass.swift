import Foundation
import Observation
#if canImport(AppTrackingTransparency)
import AppTrackingTransparency
#endif

/// Was Litfaß vom Werbe-SDK braucht. Im Release-Build erfüllt das `Litfassmaschine` (LevelPlay),
/// in Unit-Tests eine Attrappe; ohne SDK bleibt die Stelle leer und es gibt keine Werbung.
@MainActor
protocol Plakatierer: AnyObject {
    func anwerfen(schluessel: String, persoenlich: Bool, fertig: @escaping @MainActor (Bool) -> Void)
    func einwilligen(persoenlich: Bool)
    /// Pause und Tipp vorladen; `bescheid` meldet jede neue Ladelage.
    func vorladen(pause: String?, tipp: String?, bescheid: @escaping @MainActor () -> Void)
    var pauseBereit: Bool { get }
    var tippGeladen: Bool { get }
    /// Zeigt die Pause; `false`, wenn keine geladen war. `danach` kommt nach dem Schließen.
    func pauseZeigen(danach: @escaping @MainActor () -> Void) -> Bool
    /// Zeigt das Belohnungsvideo; `ergebnis` meldet, ob die Belohnung verdient wurde.
    func tippZeigen(ergebnis: @escaping @MainActor (Bool) -> Void) -> Bool
}

/// Zugang zur iOS-Tracking-Erlaubnis.
@MainActor
protocol Spurfrage {
    func lesen() -> Spurfreigabe
    /// Zeigt die iOS-Abfrage (nur wenn noch offen) und liefert die Antwort.
    func erbitten() async -> Spurfreigabe
}

/// Die echte Abfrage über AppTrackingTransparency.
struct SystemSpurfrage: Spurfrage {
    func lesen() -> Spurfreigabe {
        #if canImport(AppTrackingTransparency)
        return Self.uebersetzt(ATTrackingManager.trackingAuthorizationStatus)
        #else
        return .abgelehnt
        #endif
    }

    func erbitten() async -> Spurfreigabe {
        #if canImport(AppTrackingTransparency)
        let vorher = lesen()
        if vorher != .offen { return vorher }
        let antwort = await ATTrackingManager.requestTrackingAuthorization()
        return Self.uebersetzt(antwort)
        #else
        return .abgelehnt
        #endif
    }

    #if canImport(AppTrackingTransparency)
    /// Künftige, heute unbekannte Werte zählen wie eine Ablehnung.
    static func uebersetzt(_ status: ATTrackingManager.AuthorizationStatus) -> Spurfreigabe {
        switch status {
        case .authorized: return .erlaubt
        case .notDetermined: return .offen
        case .restricted: return .eingeschraenkt
        case .denied: return .abgelehnt
        @unknown default: return .abgelehnt
        }
    }
    #endif
}

/// Werbung der Gratisversion zur Laufzeit: hält die `Reklamelage`, führt aus, was sie verlangt,
/// und spricht mit dem SDK. Pro schaltet alles ab.
@MainActor
@Observable
final class Litfass {
    private(set) var lage: Reklamelage
    private(set) var takt: Pausentakt
    /// Ein Belohnungsvideo ist geladen und darf angeboten werden.
    private(set) var tippBereit = false
    /// Pause und Tipp sind beim SDK bestellt.
    private var bestellt = false
    /// Ein Vollbild (Pause oder Tipp) liegt gerade über dem Spiel.
    private(set) var laeuftGerade = false

    let konzession: Litfasskonzession?
    private let plakat: (any Plakatierer)?
    private let spur: any Spurfrage
    private let merkzettel: UserDefaults
    private let uhr: @MainActor () -> Date

    static let gelesenSchluessel = "murmelwerk.litfass.vorabGelesen"

    init(konzession: Litfasskonzession?,
         schalter: Litfassschalter,
         plakat: (any Plakatierer)?,
         spur: any Spurfrage,
         merkzettel: UserDefaults,
         uhr: @escaping @MainActor () -> Date = { Date() }) {
        self.konzession = konzession
        self.plakat = plakat
        self.spur = spur
        self.merkzettel = merkzettel
        self.uhr = uhr
        var anfang = Reklamelage(schalter: schalter, konzessioniert: konzession != nil, motorEingebaut: plakat != nil)
        anfang.hinweisGelesen = merkzettel.bool(forKey: Self.gelesenSchluessel)
        anfang.freigabe = spur.lesen()
        lage = anfang
        takt = Pausentakt.laden(merkzettel)
    }

    /// Aufbau für die echte App. In Probe-, Schaubild- und Testläufen wird kein SDK erzeugt.
    static func ausInfoPlist() -> Litfass {
        let prozess = ProcessInfo.processInfo
        let schalter = Litfassschalter.aus(argumente: prozess.arguments, umgebung: prozess.environment)
        var plakat: (any Plakatierer)?
        #if canImport(IronSource)
        if !schalter.stumm { plakat = Litfassmaschine() }
        #endif
        return Litfass(konzession: Litfasskonzession.lesen(aus: Bundle.main.infoDictionary),
                       schalter: schalter, plakat: plakat, spur: SystemSpurfrage(), merkzettel: .standard)
    }

    // MARK: Für die Oberfläche

    var brauchtHinweis: Bool { lage.brauchtHinweis }
    var freigabe: Spurfreigabe { lage.freigabe }
    var streifenSichtbar: Bool { lage.streifenSichtbar }
    var streifenUnterwegs: Bool { lage.streifenUnterwegs }
    var schrankSichtbar: Bool { lage.schrankSichtbar }

    // MARK: Eingänge

    /// Nach jeder StoreKit-Prüfung und bei jeder Änderung des Kaufstands.
    func kaufstand(pro: Bool) {
        lage.kaufGeprueft = true
        lage.pro = pro
        if pro { tippBereit = false }
        motorAnwerfenFallsFaellig()
        nachschubBestellen()
    }

    /// Knopf „Weiter“ auf der Vorab-Karte: merken, iOS fragen lassen (nur solange offen), SDK starten.
    func hinweisBestaetigt() async {
        merkzettel.set(true, forKey: Self.gelesenSchluessel)
        lage.hinweisGelesen = true
        lage.freigabe = spur.lesen()
        if lage.systemFrageFaellig {
            lage.freigabe = await spur.erbitten()
        }
        neuGelesen()
        motorAnwerfenFallsFaellig()
    }

    /// Tracking-Erlaubnis neu lesen (z. B. zurück aus den iOS-Einstellungen) und dem SDK melden.
    func neuGelesen() {
        lage.freigabe = spur.lesen()
        guard lage.motor == .laeuft, !lage.pro else { return }
        plakat?.einwilligen(persoenlich: lage.persoenlich)
    }

    /// Ein Level ist gelöst und der Ergebnis-Bildschirm steht: Takt zählen, vielleicht eine Pause.
    func levelGeloest() {
        guard lage.werbungAktiv else { return }
        takt.levelGezaehlt()
        takt.sichern(merkzettel)
        let zeitpunkt = uhr()
        guard takt.faellig(um: zeitpunkt), lage.vollbildErlaubt, !laeuftGerade,
              let plakat, plakat.pauseBereit else { return }
        laeuftGerade = true
        let gezeigt = plakat.pauseZeigen { [weak self] in
            self?.laeuftGerade = false
        }
        if gezeigt {
            takt.pauseGelaufen(um: zeitpunkt)
            takt.sichern(merkzettel)
        } else {
            laeuftGerade = false
        }
    }

    /// Freiwilliges Belohnungsvideo für einen Hinweis. `fertig(true)` nur bei verdienter Belohnung.
    func tippAnsehen(_ fertig: @escaping @MainActor (Bool) -> Void) {
        guard lage.vollbildErlaubt, !laeuftGerade, let plakat, plakat.tippGeladen else {
            fertig(false)
            return
        }
        laeuftGerade = true
        var gemeldet = false
        let gestartet = plakat.tippZeigen { [weak self] verdient in
            guard !gemeldet else { return }
            gemeldet = true
            self?.laeuftGerade = false
            self?.tippLageLesen()
            fertig(verdient)
        }
        if !gestartet && !gemeldet {
            gemeldet = true
            laeuftGerade = false
            fertig(false)
        }
    }

    // MARK: Ablauf

    private func motorAnwerfenFallsFaellig() {
        guard lage.startFaellig, let plakat, let konzession else { return }
        lage.freigabe = spur.lesen()
        lage.motor = .startet
        plakat.anwerfen(schluessel: konzession.appSchluessel, persoenlich: lage.persoenlich) { [weak self] geklappt in
            self?.motorMeldet(geklappt)
        }
    }

    private func motorMeldet(_ geklappt: Bool) {
        lage.motor = geklappt ? .laeuft : .gescheitert
        nachschubBestellen()
    }

    /// Vorladen, aber nie für Pro: Wer kauft, während das SDK noch startet, bekommt keine Anzeige mehr geladen.
    private func nachschubBestellen() {
        guard lage.vollbildErlaubt, !bestellt, let konzession else { return }
        bestellt = true
        plakat?.vorladen(pause: konzession.pausenEinheit, tipp: konzession.tippEinheit) { [weak self] in
            self?.tippLageLesen()
        }
    }

    /// Bereitschaft des Belohnungsvideos neu lesen; Pro bekommt nie eines angeboten.
    private func tippLageLesen() {
        tippBereit = lage.vollbildErlaubt && plakat?.tippGeladen == true
    }
}
