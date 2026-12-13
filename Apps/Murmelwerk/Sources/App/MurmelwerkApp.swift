import MurmelCore
import SwiftUI

/// Wohin der Navigationsstapel führt.
enum Ziel: Hashable {
    case karte
    case tisch(String)
    case wiese
}

/// Gemeinsame Dienste der Halle: Navigationspfad, Blätter, Klangorgel.
@MainActor
final class Hallendienst: ObservableObject {
    @Published var pfad: [Ziel] = []
    @Published var kasseOffen = false
    @Published var schrankOffen = false
    /// Welt, die auf der Karte hervorgehoben wird (nach Level 20 die Welt 2).
    @Published var blickAufWelt: Int?
    /// Bahn aus einem Link oder dem Regal, die gerade über allem vorgespielt wird.
    @Published var vorspiel: Vorspielstueck?
    /// Zählt hoch, wenn das Freie Bauen eine andere Bahn bekommt (baut die Ansicht neu auf).
    @Published private(set) var wiesenstand = 0
    let orgel: Klangorgel

    init(stumm: Bool) {
        orgel = Klangorgel(stumm: stumm)
    }

    /// Geöffneter Link. Fremde Adressen werden übergangen. Der Werkzeugschrank geht zu; eine offene Bezahlseite
    /// bleibt (dort kann ein Kauf laufen), das Vorspiel wartet dahinter.
    func linkGeoeffnet(_ adresse: URL) {
        switch Bahnpost.oeffnen(adresse) {
        case .bahn(let teile): vorspiel = Vorspielstueck(herkunft: .post, inhalt: .bahn(teile))
        case .mangel(let mangel): vorspiel = Vorspielstueck(herkunft: .post, inhalt: .mangel(mangel))
        case nil: return
        }
        schrankOffen = false
    }

    func vorlegen(_ fach: Regalbahn) {
        vorspiel = Vorspielstueck(herkunft: .regal(fach.id), inhalt: .bahn(fach.teile))
    }

    /// Nach dem Übernehmen: Freies Bauen frisch aufbauen und zeigen.
    func zurWiese() {
        wiesenstand += 1
        pfad = [.wiese]
        vorspiel = nil
    }

    /// Nach einem gelösten Level weiter: nächstes Level oder am Weltende die Karte.
    func weiterNach(_ plan: Bahnplan, pro: Bool, buch: Werkbuch) {
        let welt = Levelregal.welt(plan.welt)
        if let folgend = welt.first(where: { $0.nr == plan.nr + 1 }) {
            pfad = [.karte, .tisch(folgend.id)]
            return
        }
        blickAufWelt = plan.welt + 1 <= 3 ? plan.welt + 1 : nil
        pfad = [.karte]
    }
}

@main
struct MurmelwerkApp: App {
    @StateObject private var buch: Werkbuch
    @StateObject private var regler: Werkstattregler
    @StateObject private var kasse: Freischalter
    @StateObject private var halle: Hallendienst
    @State private var litfass: Litfass
    @Environment(\.scenePhase) private var phase

    init() {
        let zettel = Anlaufzettel.jetzt
        let ablage: UserDefaults
        if zettel.probe, let frisch = UserDefaults(suiteName: "murmelwerk.probe") {
            frisch.removePersistentDomain(forName: "murmelwerk.probe")
            ablage = frisch
        } else {
            ablage = .standard
        }
        _buch = StateObject(wrappedValue: Werkbuch(fluechtig: zettel.probe))
        _regler = StateObject(wrappedValue: Werkstattregler(ablage: ablage))
        _kasse = StateObject(wrappedValue: Freischalter())
        _halle = StateObject(wrappedValue: Hallendienst(stumm: zettel.probe))
        _litfass = State(initialValue: Litfass.ausInfoPlist())
    }

    var body: some Scene {
        WindowGroup {
            Werkhalle()
                .environmentObject(buch)
                .environmentObject(regler)
                .environmentObject(kasse)
                .environmentObject(halle)
                .environment(litfass)
                .task {
                    await kasse.pruefen()
                    litfass.kaufstand(pro: kasse.istPro)
                    await kasse.angebotLaden()
                }
                .onChange(of: kasse.istPro) { _, pro in litfass.kaufstand(pro: pro) }
                .onChange(of: phase) { _, neu in
                    if neu == .active { litfass.neuGelesen() } else { halle.orgel.schlafen() }
                }
        }
    }
}

/// Wurzel: Navigationsstapel ab dem Eingang, Bezahlseite und Werkzeugschrank als Blätter.
struct Werkhalle: View {
    @EnvironmentObject private var halle: Hallendienst
    @EnvironmentObject private var buch: Werkbuch
    @EnvironmentObject private var kasse: Freischalter

    var body: some View {
        ZStack {
            stapel
                .accessibilityHidden(halle.vorspiel != nil)
            if let stueck = halle.vorspiel {
                Vorspiel(stueck: stueck)
                    .id(stueck.id)
                    .zIndex(1)
            }
        }
        .fullScreenCover(isPresented: $halle.kasseOffen) { Kassenblatt() }
        .sheet(isPresented: $halle.schrankOffen) { Werkzeugschrank() }
        .onOpenURL { halle.linkGeoeffnet($0) }
        .onAppear(perform: szeneAufbauen)
    }

    private var stapel: some View {
        NavigationStack(path: $halle.pfad) {
            Eingang()
                .navigationDestination(for: Ziel.self) { ziel in
                    switch ziel {
                    case .karte:
                        Weltkarte()
                    case .tisch(let id):
                        if let plan = Levelregal.plan(id) {
                            Werktisch(plan: plan, gemerkt: buch.bau(id))
                                .id(id)
                        }
                    case .wiese:
                        Spielwiese(gemerkt: buch.wiese)
                            .id(halle.wiesenstand)
                    }
                }
        }
        .tint(Color(Werkfarben.werkbank.akzent))
    }

    /// Screenshot-Szenen (nur mit -murmelSchaubild): Fortschritt vorbelegen, Ziel öffnen.
    private func szeneAufbauen() {
        if let post = Anlaufzettel.jetzt.post { halle.linkGeoeffnet(post) }
        guard let szene = Anlaufzettel.jetzt.szene else { return }
        var sterne: [String: Int] = [:]
        for plan in Levelregal.alle where plan.welt == 1 || (plan.welt == 2 && plan.nr <= 7) {
            sterne[plan.id] = [3, 3, 2, 3, 3, 1, 3][(plan.nr + plan.welt) % 7]
        }
        buch.vorbelegen(sterne)
        switch szene {
        case "karte": halle.pfad = [.karte]
        case "lauf": halle.pfad = [.karte, .tisch(Schaubild.laufLevel)]
        case "bau": halle.pfad = [.karte, .tisch(Schaubild.bauLevel)]
        case "ergebnis": halle.pfad = [.karte, .tisch(Schaubild.ergebnisLevel)]
        case "wiese": halle.pfad = [.wiese]
        case "versand": halle.pfad = [.wiese]
        case "post": halle.vorspiel = Vorspielstueck(herkunft: .post, inhalt: .bahn(Schaubild.postbahn))
        case "kasse": halle.kasseOffen = true
        default: break
        }
    }
}

/// Festgelegte Level und Zeitpunkte für die Store-Bilder (echte Spielszenen).
enum Schaubild {
    static let laufLevel = "w2-20"
    static let bauLevel = "w1-19"
    static let ergebnisLevel = "w2-02"

    /// Bahn aus vier Gratis-Teilarten, 21 Töne, sieben der acht Glocken, alle Murmeln in den Schalen (gerechnet mit tools/murmel_sim.py).
    static let postbahn: [Setzling] = [
        Setzling(teil: .bogen, x: 120, y: 240, dreh: 2),
        Setzling(teil: .trampolin, x: 320, y: 110, dreh: 21),
        Setzling(teil: .trichter, x: 300, y: 130, dreh: 1),
        Setzling(teil: .rampe, x: 190, y: 150, dreh: 11),
        Setzling(teil: .trampolin, x: 270, y: 300, dreh: 12),
        Setzling(teil: .trichter, x: 180, y: 170, dreh: 1),
    ]
    static let postSekunden = 2.2

    static var szene: String? { Anlaufzettel.jetzt.szene }
}
