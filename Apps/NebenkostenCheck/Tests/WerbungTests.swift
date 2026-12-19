import Foundation
import Testing
@testable import NebenkostenCheck

/// Attrappe des Werbe-SDKs: zählt Starts und merkt sich, was hineingegeben wurde.
@MainActor
private final class ProbeNetz: Werbenetz {
    var antwort = true
    private(set) var starts: [(schluessel: String, zugeschnitten: Bool)] = []
    private(set) var einwilligungen: [Bool] = []

    func starten(appSchluessel: String, zugeschnitten: Bool) async -> Bool {
        starts.append((appSchluessel, zugeschnitten))
        return antwort
    }

    func einwilligungSetzen(zugeschnitten: Bool) {
        einwilligungen.append(zugeschnitten)
    }
}

/// Reine Regel: Info-Schalter und Entscheidung über den Werbeplatz.
@Suite("Werbung: Regel", .timeLimit(.minutes(1)))
struct WerbeRegelTests {

    @Test func platzhalterUndOffBedeutenWerbefrei() {
        #expect(Werbeeinrichtung.lesen(["NKWerbenetz": "off", "NKWerbenetzSchluessel": "k", "NKWerbenetzBanner": "b"]) == nil)
        #expect(Werbeeinrichtung.lesen(["NKWerbenetz": "levelplay", "NKWerbenetzSchluessel": "PLATZHALTER", "NKWerbenetzBanner": "b"]) == nil)
        #expect(Werbeeinrichtung.lesen(["NKWerbenetz": "levelplay", "NKWerbenetzSchluessel": "$(LP_KEY)", "NKWerbenetzBanner": "b"]) == nil)
        #expect(Werbeeinrichtung.lesen(["NKWerbenetz": "levelplay", "NKWerbenetzSchluessel": "k", "NKWerbenetzBanner": "  "]) == nil)
        #expect(Werbeeinrichtung.lesen(nil) == nil)
        let ok = Werbeeinrichtung.lesen(["NKWerbenetz": " LevelPlay ", "NKWerbenetzSchluessel": "2987e77b5", "NKWerbenetzBanner": "25g9y9bre155x63n"])
        #expect(ok == Werbeeinrichtung(appSchluessel: "2987e77b5", bannerEinheit: "25g9y9bre155x63n"))
    }

    @Test func infoPlistDerAppIstEingerichtetOderBewusstAus() {
        // Im Test-Host liest die App ihre echte Info.plist. Entweder vollständig eingerichtet oder "off".
        let info = Bundle.main.infoDictionary
        let schalter = (info?["NKWerbenetz"] as? String)?.lowercased()
        if schalter == "levelplay" {
            #expect(Werbeeinrichtung.lesen(info) != nil, "Schalter steht auf levelplay, aber Schlüssel oder Banner fehlt.")
        }
    }

    @Test func werbefreiStehtUnterDenErstenDreiProVorteilen() {
        #expect(PaywallVorteile.schluessel.prefix(3).contains("paywall.benefit.werbefrei"))
    }

    @Test func vorDerKaufpruefungNieWerbung() {
        var lage = WerbeLage(eingerichtet: true, sdkImBuild: true, aufklaerungGelesen: true)
        #expect(WerbeRegel.platz(lage) == .keiner)
        #expect(!WerbeRegel.sdkDarfStarten(lage))
        lage.kaeufeGeprueft = true
        #expect(WerbeRegel.platz(lage) == .banner)
    }

    @Test func abonnentSiehtNieWerbungUndNieDenIOSDialog() {
        for gelesen in [false, true] {
            for freigabe in WerbeIDFreigabe.allCases {
                let lage = WerbeLage(vollversion: true, kaeufeGeprueft: true, eingerichtet: true, sdkImBuild: true,
                                     aufklaerungGelesen: gelesen, freigabe: freigabe)
                #expect(WerbeRegel.platz(lage) == .keiner)
                #expect(!WerbeRegel.sdkDarfStarten(lage))
                #expect(!WerbeRegel.einstellungSichtbar(lage))
                #expect(!WerbeRegel.systemDialogFaellig(lage))
            }
        }
    }

    @Test func aufklaerungVorBannerUndSDKErstDanach() {
        var lage = WerbeLage(kaeufeGeprueft: true, eingerichtet: true, sdkImBuild: true)
        #expect(WerbeRegel.platz(lage) == .aufklaerung)
        #expect(!WerbeRegel.sdkDarfStarten(lage))
        #expect(!WerbeRegel.systemDialogFaellig(lage), "iOS-Dialog erst nach „Weiter“.")
        lage.aufklaerungGelesen = true
        #expect(WerbeRegel.sdkDarfStarten(lage))
        #expect(WerbeRegel.systemDialogFaellig(lage))
    }

    @Test func iOSDialogNurSolangeIOSNochNichtGefragtHat() {
        for freigabe in [WerbeIDFreigabe.erteilt, .verweigert] {
            let lage = WerbeLage(kaeufeGeprueft: true, eingerichtet: true, sdkImBuild: true,
                                 aufklaerungGelesen: true, freigabe: freigabe)
            #expect(!WerbeRegel.systemDialogFaellig(lage))
            #expect(WerbeRegel.sdkDarfStarten(lage), "Auch ohne Freigabe läuft neutrale Werbung.")
        }
    }

    @Test func zugeschnittenNurBeiFreigabeDurchIOS() {
        #expect(WerbeRegel.zugeschnittenErlaubt(.erteilt))
        #expect(!WerbeRegel.zugeschnittenErlaubt(.verweigert))
        #expect(!WerbeRegel.zugeschnittenErlaubt(.ungefragt))
    }

    @Test func automationZeigtNurAttrappeUndFragtIOSNie() {
        var lage = WerbeLage(kaeufeGeprueft: true, automation: true, eingerichtet: true, sdkImBuild: true,
                             aufklaerungGelesen: true)
        #expect(WerbeRegel.platz(lage) == .keiner)
        lage.attrappe = true
        #expect(WerbeRegel.platz(lage) == .attrappe)
        #expect(!WerbeRegel.sdkDarfStarten(lage))
        #expect(!WerbeRegel.systemDialogFaellig(lage))
        lage.aufklaerungGelesen = false
        #expect(WerbeRegel.platz(lage) == .aufklaerung)
    }

    @Test func ohneSDKOderEinrichtungKeinPlatz() {
        #expect(WerbeRegel.platz(WerbeLage(kaeufeGeprueft: true, eingerichtet: true, sdkImBuild: false)) == .keiner)
        #expect(WerbeRegel.platz(WerbeLage(kaeufeGeprueft: true, eingerichtet: false, sdkImBuild: true)) == .keiner)
    }
}

/// Stellt iOS nach: aktueller ATT-Stand und was der Dialog liefern würde.
@MainActor
private final class IOSFreigabeProbe {
    var stand: WerbeIDFreigabe = .ungefragt
    /// Antwort, die die Person im iOS-Dialog gibt.
    var dialogAntwort: WerbeIDFreigabe = .verweigert
    private(set) var dialoge = 0
    /// Zahl der SDK-Starts in dem Moment, in dem iOS gefragt hat.
    private(set) var startsBeimDialog: Int?
    weak var netz: ProbeNetz?

    func dialog() async {
        dialoge += 1
        startsBeimDialog = netz?.starts.count
        guard stand == .ungefragt else { return }
        stand = dialogAntwort
    }
}

/// Ablauf mit Attrappen-SDK: Aufklärung, iOS-Dialog, Kauf/Restore, Fehlstart, Rückkehr aus iOS.
@Suite("Werbung: Ablauf", .timeLimit(.minutes(1)))
@MainActor
struct WerbeSteuerungTests {
    private let einrichtung = Werbeeinrichtung(appSchluessel: "key", bannerEinheit: "unit")

    private func frischerSpeicher() -> UserDefaults {
        let name = "nk.werbung.test.\(UUID().uuidString)"
        let speicher = UserDefaults(suiteName: name)!
        speicher.removePersistentDomain(forName: name)
        return speicher
    }

    private func steuerung(netz: ProbeNetz?, speicher: UserDefaults, ios: IOSFreigabeProbe,
                           automation: Bool = false, attrappe: Bool = false,
                           erzwungen: Bool = false) -> WerbeSteuerung {
        ios.netz = netz
        return WerbeSteuerung(einrichtung: einrichtung, automation: automation, attrappe: attrappe,
                              vollversionErzwungen: erzwungen, speicher: speicher, netz: netz,
                              freigabeLesen: { ios.stand },
                              trackingAnfragen: { await ios.dialog() })
    }

    @Test func gratisnutzerSiehtAufklaerungUndSDKWartet() async {
        let netz = ProbeNetz()
        let ios = IOSFreigabeProbe()
        let s = steuerung(netz: netz, speicher: frischerSpeicher(), ios: ios)
        #expect(s.anzeige == .nichts)
        await s.kaeufeGeprueft(vollversion: false)
        #expect(s.anzeige == .aufklaerung)
        #expect(netz.starts.isEmpty)
        #expect(ios.dialoge == 0, "iOS-Dialog darf nicht vor „Weiter“ erscheinen.")
    }

    @Test func weiterFuehrtImmerZumIOSDialogVorDemStart() async {
        let netz = ProbeNetz()
        let ios = IOSFreigabeProbe()
        let s = steuerung(netz: netz, speicher: frischerSpeicher(), ios: ios)
        await s.kaeufeGeprueft(vollversion: false)
        await s.aufklaerungAbschliessen()
        #expect(ios.dialoge == 1)
        #expect(ios.startsBeimDialog == 0, "iOS-Dialog muss vor dem SDK-Start kommen.")
        #expect(netz.starts.count == 1)
        #expect(netz.starts.first?.schluessel == "key")
        #expect(s.anzeige == .banner(einheit: "unit"))
    }

    /// App Review 19.12.2026 (2.1): Der iOS-Dialog muss beim ersten Start kommen, ohne Reiterwechsel.
    @Test func beimStartFragtIOSSofortUndNurEinmal() async {
        let netz = ProbeNetz()
        let ios = IOSFreigabeProbe()
        let s = steuerung(netz: netz, speicher: frischerSpeicher(), ios: ios)
        await s.kaeufeGeprueft(vollversion: false)
        await s.beimStartFragen(appAktiv: true)
        #expect(ios.dialoge == 1)
        #expect(ios.startsBeimDialog == 0, "iOS-Dialog muss vor dem SDK-Start kommen.")
        #expect(s.anzeige == .banner(einheit: "unit"))
        await s.beimStartFragen(appAktiv: true)
        #expect(ios.dialoge == 1, "Kein zweiter Dialog bei Rückkehr in die App.")
    }

    /// Prüfer-Befund 19.12.2026: Zeigt iOS den Dialog still nicht, darf weder das SDK starten
    /// noch die Aufklärung als erledigt gelten; beim nächsten Aktivwerden wird erneut gefragt.
    @Test func stillerDialogStartetKeinSDKUndFragtErneut() async {
        let netz = ProbeNetz()
        let ios = IOSFreigabeProbe()
        ios.dialogAntwort = .ungefragt
        let speicher = frischerSpeicher()
        let s = steuerung(netz: netz, speicher: speicher, ios: ios)
        await s.kaeufeGeprueft(vollversion: false)
        await s.beimStartFragen(appAktiv: true)
        #expect(ios.dialoge == 1)
        #expect(netz.starts.isEmpty, "Ohne iOS-Antwort startet kein SDK.")
        #expect(s.anzeige == .aufklaerung)
        #expect(speicher.bool(forKey: WerbeSteuerung.aufklaerungSchluessel) == false)
        ios.dialogAntwort = .verweigert
        await s.beimStartFragen(appAktiv: true)
        #expect(ios.dialoge == 2)
        #expect(netz.starts.first?.zugeschnitten == false)
    }

    @Test func beimStartFragtNieInaktivAboOderAutomation() async {
        let ios = IOSFreigabeProbe()
        let inaktiv = steuerung(netz: ProbeNetz(), speicher: frischerSpeicher(), ios: ios)
        await inaktiv.kaeufeGeprueft(vollversion: false)
        await inaktiv.beimStartFragen(appAktiv: false)
        #expect(ios.dialoge == 0)

        let abo = steuerung(netz: ProbeNetz(), speicher: frischerSpeicher(), ios: ios)
        await abo.kaeufeGeprueft(vollversion: true)
        await abo.beimStartFragen(appAktiv: true)
        #expect(ios.dialoge == 0)

        let test = steuerung(netz: nil, speicher: frischerSpeicher(), ios: ios,
                             automation: true, attrappe: true)
        await test.kaeufeGeprueft(vollversion: false)
        await test.beimStartFragen(appAktiv: true)
        #expect(ios.dialoge == 0)
        #expect(test.anzeige == .aufklaerung)
    }

    @Test func abgelehntStartetNeutral() async {
        let netz = ProbeNetz()
        let ios = IOSFreigabeProbe()
        ios.dialogAntwort = .verweigert
        let s = steuerung(netz: netz, speicher: frischerSpeicher(), ios: ios)
        await s.kaeufeGeprueft(vollversion: false)
        await s.aufklaerungAbschliessen()
        #expect(netz.starts.first?.zugeschnitten == false)
        #expect(s.freigabe == .verweigert)
    }

    @Test func freigegebenStartetZugeschnitten() async {
        let netz = ProbeNetz()
        let ios = IOSFreigabeProbe()
        ios.dialogAntwort = .erteilt
        let s = steuerung(netz: netz, speicher: frischerSpeicher(), ios: ios)
        await s.kaeufeGeprueft(vollversion: false)
        await s.aufklaerungAbschliessen()
        #expect(netz.starts.first?.zugeschnitten == true)
        #expect(s.freigabe == .erteilt)
    }

    @Test func hatIOSSchonEntschiedenKommtKeinZweiterDialog() async {
        let netz = ProbeNetz()
        let ios = IOSFreigabeProbe()
        ios.stand = .verweigert
        let s = steuerung(netz: netz, speicher: frischerSpeicher(), ios: ios)
        await s.kaeufeGeprueft(vollversion: false)
        await s.aufklaerungAbschliessen()
        #expect(ios.dialoge == 0)
        #expect(netz.starts.first?.zugeschnitten == false)
    }

    @Test func aufklaerungBleibtGespeichert() async {
        let speicher = frischerSpeicher()
        let ios = IOSFreigabeProbe()
        let s = steuerung(netz: ProbeNetz(), speicher: speicher, ios: ios)
        await s.kaeufeGeprueft(vollversion: false)
        await s.aufklaerungAbschliessen()

        let spaeteresNetz = ProbeNetz()
        let spaeter = steuerung(netz: spaeteresNetz, speicher: speicher, ios: ios)
        await spaeter.kaeufeGeprueft(vollversion: false)
        #expect(spaeter.anzeige == .banner(einheit: "unit"))
        #expect(spaeteresNetz.starts.count == 1)
        #expect(ios.dialoge == 1, "Beim nächsten Start fragt die App nicht erneut.")
    }

    @Test func aenderungInIOSErreichtDasLaufendeSDK() async {
        let netz = ProbeNetz()
        let ios = IOSFreigabeProbe()
        ios.dialogAntwort = .verweigert
        let s = steuerung(netz: netz, speicher: frischerSpeicher(), ios: ios)
        await s.kaeufeGeprueft(vollversion: false)
        await s.aufklaerungAbschliessen()
        ios.stand = .erteilt
        s.freigabeAbgleichen()
        #expect(s.freigabe == .erteilt)
        #expect(netz.einwilligungen == [true])
        s.freigabeAbgleichen()
        #expect(netz.einwilligungen == [true], "Ohne Änderung kein neues Signal.")
        #expect(netz.starts.count == 1)
    }

    @Test func abonnentStartetNieUndSiehtKeinenDialog() async {
        let netz = ProbeNetz()
        let speicher = frischerSpeicher()
        speicher.set(true, forKey: WerbeSteuerung.aufklaerungSchluessel)
        let ios = IOSFreigabeProbe()
        let s = steuerung(netz: netz, speicher: speicher, ios: ios)
        await s.kaeufeGeprueft(vollversion: true)
        await s.aufklaerungAbschliessen()
        #expect(netz.starts.isEmpty)
        #expect(ios.dialoge == 0)
        #expect(s.anzeige == .nichts)
        #expect(!s.einstellungSichtbar)
    }

    @Test func kaufOderRestoreEntferntBannerSofortUndNaechsterStartOhneSDK() async {
        let netz = ProbeNetz()
        let speicher = frischerSpeicher()
        let ios = IOSFreigabeProbe()
        let s = steuerung(netz: netz, speicher: speicher, ios: ios)
        await s.kaeufeGeprueft(vollversion: false)
        await s.aufklaerungAbschliessen()
        #expect(s.anzeige == .banner(einheit: "unit"))
        await s.aboGeaendert(vollversion: true)
        #expect(s.anzeige == .nichts)

        // Nächster App-Start: Aufklärung ist gespeichert, aber die Kaufprüfung meldet Pro.
        let naechstesNetz = ProbeNetz()
        let neu = steuerung(netz: naechstesNetz, speicher: speicher, ios: ios)
        await neu.kaeufeGeprueft(vollversion: true)
        #expect(naechstesNetz.starts.isEmpty)
        #expect(neu.anzeige == .nichts)
    }

    @Test func fehlstartVersuchtEsNurEinmal() async {
        let netz = ProbeNetz()
        netz.antwort = false
        let s = steuerung(netz: netz, speicher: frischerSpeicher(), ios: IOSFreigabeProbe())
        await s.kaeufeGeprueft(vollversion: false)
        await s.aufklaerungAbschliessen()
        await s.aboGeaendert(vollversion: false)
        await s.aufklaerungAbschliessen()
        #expect(netz.starts.count == 1)
        #expect(s.startVersuche == 1)
        #expect(s.anzeige == .nichts)
    }

    @Test func uiTestFlagsZeigenAttrappeOhneSDKUndOhneDialog() async {
        let ios = IOSFreigabeProbe()
        let s = steuerung(netz: nil, speicher: frischerSpeicher(), ios: ios, automation: true, attrappe: true)
        await s.kaeufeGeprueft(vollversion: false)
        #expect(s.anzeige == .aufklaerung)
        await s.aufklaerungAbschliessen()
        #expect(s.anzeige == .attrappe)
        #expect(ios.dialoge == 0)

        let pro = steuerung(netz: nil, speicher: frischerSpeicher(), ios: ios, automation: true, attrappe: true,
                            erzwungen: true)
        await pro.kaeufeGeprueft(vollversion: false)
        #expect(pro.anzeige == .nichts)
    }

    @Test func ohneSDKImBuildBleibtDieAppWerbefrei() async {
        let s = steuerung(netz: nil, speicher: frischerSpeicher(), ios: IOSFreigabeProbe())
        await s.kaeufeGeprueft(vollversion: false)
        #expect(s.anzeige == .nichts)
        #expect(!s.einstellungSichtbar)
    }
}
