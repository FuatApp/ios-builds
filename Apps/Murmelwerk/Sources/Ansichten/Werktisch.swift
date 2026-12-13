import MurmelCore
import SwiftUI

/// Level-Bildschirm: Brett, Werkzeugleiste (Los/Halt, Rückgängig, Drehen, Abräumen, Hinweis), Vorratsleiste.
struct Werktisch: View {
    let plan: Bahnplan
    @StateObject private var runde: Tischrunde
    @EnvironmentObject private var halle: Hallendienst
    @EnvironmentObject private var buch: Werkbuch
    @EnvironmentObject private var kasse: Freischalter
    @EnvironmentObject private var regler: Werkstattregler
    @Environment(Litfass.self) private var litfass
    @State private var brettRahmen: CGRect = .zero
    @State private var zugPlatz: Int?
    @State private var ohneTippVideo = false

    init(plan: Bahnplan, gemerkt: [Werkstueck]) {
        self.plan = plan
        _runde = StateObject(wrappedValue: Tischrunde(plan: plan, gemerkt: gemerkt))
    }

    private var farben: Weltfarben { Werkfarben.welt(plan.welt) }

    var body: some View {
        VStack(spacing: 8) {
            kopf
            Brettansicht(runde: runde)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 8)
            leiste
            vorratsleiste
        }
        .coordinateSpace(name: "werktisch")
        .onPreferenceChange(BrettRahmenSchluessel.self) { brettRahmen = $0 }
        .background(Papiergrund(welt: plan.welt))
        .overlay {
            if case .fertig(let urteil) = runde.gang {
                Urteilsblatt(plan: plan, urteil: urteil, runde: runde)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.easeOut(duration: 0.2), value: runde.gang)
        .navigationTitle(Text(verbatim: "\(plan.welt)-\(String(format: "%02d", plan.nr))"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: tippHolen) {
                    Image(systemName: runde.tippGenutzt ? "lightbulb.fill" : "lightbulb")
                }
                .disabled(runde.tippGenutzt || runde.gang != .bauen || runde.naechsterTipp == nil)
                .accessibilityLabel(Text("tisch.tipp"))
                .accessibilityIdentifier("tisch.tipp")
            }
        }
        .alert(Text("tisch.tipp.ohne"), isPresented: $ohneTippVideo) {
            Button("tisch.tipp.trotzdem") { runde.zeigeTipp(runde.naechsterTipp) }
            Button("tisch.tipp.spaeter", role: .cancel) {}
        }
        .onAppear {
            runde.orgel = halle.orgel
            runde.regler = regler
            szeneVorbereiten()
        }
        .onDisappear { buch.merkeBau(plan.id, runde.stuecke) }
        .onChange(of: runde.stuecke) { _, neu in buch.merkeBau(plan.id, neu) }
        .onChange(of: runde.gang) { _, gang in
            if case .fertig(let urteil) = gang, urteil.sterne > 0 {
                buch.eintragen(plan.id, sterne: urteil.sterne)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    // Nur, wenn das Ergebnis noch dasteht: nicht im nächsten Level, nicht über einer Bahn per Link.
                    guard case .fertig = runde.gang, halle.pfad.last == .tisch(plan.id),
                          halle.vorspiel == nil, !halle.kasseOffen else { return }
                    litfass.levelGeloest()
                }
            }
        }
        .onChange(of: halle.vorspiel) { _, stueck in
            if stueck != nil && runde.gang == .rollen { runde.anhalten() }
        }
    }

    // MARK: Teile der Seite

    private var kopf: some View {
        HStack(spacing: 14) {
            Label {
                Text(verbatim: "\(plan.start.murmeln.count)")
            } icon: {
                Image(systemName: "circle.fill").foregroundStyle(Color(Werkfarben.glasFarbe(plan.start.murmeln.first ?? 0)))
            }
            if !plan.glocken.isEmpty {
                Label {
                    Text(verbatim: "\(plan.glocken.count)")
                } icon: {
                    Image(systemName: "bell.fill").foregroundStyle(farben.messingFarbe)
                }
            }
            Label {
                Text(verbatim: "≤ \(plan.par)")
            } icon: {
                Image(systemName: "star.fill").foregroundStyle(farben.messingFarbe)
            }
            .accessibilityLabel(Text("tisch.par"))
            Spacer()
            if let lied = plan.lied {
                Label {
                    Text(Liedbuch.titel(lied))
                } icon: {
                    Image(systemName: "music.note")
                }
                .foregroundStyle(farben.akzentFarbe)
                .accessibilityIdentifier("tisch.lied")
            }
        }
        .font(.werk(.subheadline, .semibold))
        .foregroundStyle(farben.tintenFarbe)
        .padding(.horizontal, 16)
    }

    private var leiste: some View {
        HStack(spacing: 10) {
            if regler.linkshaendig { losKnopf }
            werkzeug("arrow.uturn.backward", "tisch.zurueck", aktiv: runde.kannRueckgaengig) { runde.rueckgaengig() }
            werkzeug("rotate.left", "tisch.drehen.links", aktiv: runde.auswahl != nil) { runde.drehe(1) }
            werkzeug("rotate.right", "tisch.drehen.rechts", aktiv: runde.auswahl != nil) { runde.drehe(-1) }
            werkzeug("tray.and.arrow.down", "tisch.einraeumen", aktiv: runde.auswahl != nil) { runde.zurueckInDenVorrat() }
            werkzeug("trash", "tisch.abraeumen", aktiv: !runde.stuecke.isEmpty) { runde.abraeumen() }
            if !regler.linkshaendig { losKnopf }
        }
        .padding(.horizontal, 12)
    }

    private var losKnopf: some View {
        Button {
            if runde.gang == .bauen { runde.los() } else { runde.anhalten() }
        } label: {
            Label(runde.gang == .bauen ? LocalizedStringKey("tisch.los") : LocalizedStringKey("tisch.halt"),
                  systemImage: runde.gang == .bauen ? "play.fill" : "stop.fill")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(Holzknopf(gross: true, farbe: farben))
        .accessibilityIdentifier("tisch.los")
    }

    private func werkzeug(_ bild: String, _ kennung: String, aktiv: Bool, _ tun: @escaping () -> Void) -> some View {
        Button(action: tun) {
            Image(systemName: bild)
                .font(.werk(.title3, .semibold))
                .frame(width: 44, height: 44)
                .background(Circle().fill(farben.papierFarbe))
                .overlay(Circle().stroke(farben.nussFarbe.opacity(aktiv ? 1 : 0.3), lineWidth: 2))
        }
        .foregroundStyle(farben.tintenFarbe)
        .disabled(!aktiv || runde.gang != .bauen)
        .opacity(aktiv && runde.gang == .bauen ? 1 : 0.4)
        .accessibilityLabel(Text(LocalizedStringKey(kennung)))
        .accessibilityIdentifier(kennung)
    }

    private var vorratsleiste: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Array(runde.vorratsArten.enumerated()), id: \.offset) { platz, art in
                    vorratsfach(platz: platz, teil: art.teil, ton: art.ton)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .frame(height: 92)
        .background(farben.holzFarbe.opacity(0.35))
        .accessibilityIdentifier("tisch.vorrat")
    }

    private func vorratsfach(platz: Int, teil: Bauteil, ton: Int?) -> some View {
        let belegt = runde.belegt(platz)
        let gewaehlt = runde.vorratWahl == platz
        return VStack(spacing: 2) {
            Teilbild(teil: teil, ton: ton, welt: plan.welt)
                .frame(width: 64, height: 50)
            Text(Teilnamen.name(teil))
                .font(.werk(.caption2, .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(width: 76, height: 76)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(farben.papierFarbe.opacity(belegt ? 0.4 : 1)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(gewaehlt ? farben.akzentFarbe : farben.nussFarbe.opacity(0.5), lineWidth: gewaehlt ? 3 : 1.5))
        .opacity(belegt ? 0.35 : 1)
        .foregroundStyle(farben.tintenFarbe)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !belegt, runde.gang == .bauen else { return }
            runde.vorratWahl = gewaehlt ? nil : platz
        }
        .gesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .named("werktisch"))
                .onChanged { wert in
                    guard !belegt else { return }
                    zugPlatz = platz
                    runde.zeigeGeist(platz: platz, bei: brettPunkt(wert.location))
                }
                .onEnded { wert in
                    defer { zugPlatz = nil }
                    guard !belegt, let ziel = brettPunkt(wert.location) else {
                        runde.zeigeGeist(platz: platz, bei: nil)
                        return
                    }
                    runde.setze(platz: platz, bei: ziel)
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(Teilnamen.name(teil)))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("tisch.vorrat.\(platz)")
    }

    /// Ort im Koordinatenraum "werktisch" → Brettkoordinate, nil außerhalb des Bretts.
    private func brettPunkt(_ ort: CGPoint) -> (Double, Double)? {
        guard brettRahmen.width > 0, brettRahmen.contains(ort) else { return nil }
        return Zeichenwerk.brettPunkt(ort, in: brettRahmen)
    }

    private func tippHolen() {
        guard let naechster = runde.naechsterTipp else { return }
        if kasse.istPro {
            runde.zeigeTipp(naechster)
        } else if litfass.tippBereit {
            litfass.tippAnsehen { verdient in
                if verdient { runde.zeigeTipp(naechster) }
            }
        } else {
            ohneTippVideo = true
        }
    }

    /// Screenshot-Szenen: Referenzlösung setzen, Lauf an fester Stelle anhalten.
    private func szeneVorbereiten() {
        guard let szene = Schaubild.szene else { return }
        switch szene {
        case "lauf" where plan.id == Schaubild.laufLevel:
            runde.uebernehmeReferenz(alle: true)
            runde.los()
            runde.vorspulen(sekunden: 2.6)
            runde.einfrieren()
        case "bau" where plan.id == Schaubild.bauLevel:
            runde.uebernehmeReferenz(alle: false)
        case "ergebnis" where plan.id == Schaubild.ergebnisLevel:
            runde.uebernehmeReferenz(alle: true)
            runde.los()
            runde.vorspulen(sekunden: Rollwerk.zeitGrenze)
            runde.takt(Date())
        default:
            break
        }
    }
}

/// Ergebnis: Sterne, Teilezahl, Melodie noch mal, weiter / nochmal bauen.
struct Urteilsblatt: View {
    let plan: Bahnplan
    let urteil: Urteil
    @ObservedObject var runde: Tischrunde
    @EnvironmentObject private var halle: Hallendienst
    @EnvironmentObject private var buch: Werkbuch
    @EnvironmentObject private var kasse: Freischalter
    @Environment(Litfass.self) private var litfass
    @State private var sichtbar = 0

    private var farben: Weltfarben { Werkfarben.welt(plan.welt) }

    var body: some View {
        ZStack {
            Color.black.opacity(0.28).ignoresSafeArea()
            VStack(spacing: 16) {
                Text(urteil.sterne > 0 ? LocalizedStringKey("urteil.geschafft") : LocalizedStringKey("urteil.knapp"))
                    .font(.werk(.title, .heavy))
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: i < urteil.sterne ? "star.fill" : "star")
                            .font(.system(size: 40, weight: .bold))
                            .foregroundStyle(i < urteil.sterne ? farben.messingFarbe : farben.nussFarbe.opacity(0.35))
                            .scaleEffect(i < sichtbar ? 1 : 0.4)
                            .opacity(i < sichtbar || i >= urteil.sterne ? 1 : 0)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityIdentifier("urteil.sterne")
                .accessibilityValue(Text(verbatim: "\(urteil.sterne)"))
                VStack(alignment: .leading, spacing: 6) {
                    zeile(urteil.daheim == urteil.gesamt, Text(String(format: String(localized: "urteil.murmeln"),
                                                                     urteil.daheim, urteil.gesamt)))
                    if urteil.glockenGesamt > 0 {
                        zeile(urteil.glockenGetroffen == urteil.glockenGesamt,
                              Text(String(format: String(localized: "urteil.glocken"), urteil.glockenGetroffen, urteil.glockenGesamt)))
                    }
                    if plan.melodie != nil {
                        zeile(urteil.melodieStimmt, Text("urteil.melodie"))
                    }
                    zeile(urteil.teile <= plan.par, Text(String(format: String(localized: "urteil.teile"), urteil.teile, plan.par)))
                }
                .font(.werk(.body))
                HStack(spacing: 10) {
                    Button {
                        halle.orgel.an = true
                        halle.orgel.spiele(runde.letzteToene)
                    } label: {
                        Label("urteil.nochmal.hoeren", systemImage: "music.note")
                    }
                    .buttonStyle(Holzknopf(farbe: farben))
                    .disabled(runde.letzteToene.isEmpty)
                    .accessibilityIdentifier("urteil.hoeren")
                    Button { runde.weiterBauen() } label: {
                        Label("urteil.umbauen", systemImage: "hammer")
                    }
                    .buttonStyle(Holzknopf(farbe: farben))
                    .accessibilityIdentifier("urteil.umbauen")
                }
                if urteil.sterne > 0 {
                    Button {
                        halle.weiterNach(plan, pro: kasse.istPro, buch: buch)
                    } label: {
                        Label("urteil.weiter", systemImage: "arrow.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(Holzknopf(gross: true, farbe: farben))
                    .disabled(litfass.laeuftGerade)
                    .accessibilityIdentifier("urteil.weiter")
                }
            }
            .foregroundStyle(farben.tintenFarbe)
            .padding(24)
            .frame(maxWidth: 400)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(farben.papierFarbe))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(farben.nussFarbe, lineWidth: 3))
            .padding(24)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("urteil.root")
        .onAppear {
            for i in 0..<urteil.sterne {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25 + Double(i) * 0.3) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { sichtbar = i + 1 }
                    halle.orgel.schlage(stufe: 7 + i * 2, art: .glocke, staerke: 0.6)
                }
            }
        }
    }

    private func zeile(_ ok: Bool, _ text: Text) -> some View {
        HStack(spacing: 8) {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle")
                .foregroundStyle(ok ? Color(Werkfarben.hex(0x3E8A52)) : farben.akzentFarbe)
            text
        }
    }
}

/// Namen der Teile und Lieder.
enum Teilnamen {
    static func name(_ teil: Bauteil) -> LocalizedStringKey {
        switch teil {
        case .rampe: return "teil.rampe"
        case .bogen: return "teil.bogen"
        case .trichter: return "teil.trichter"
        case .wippe: return "teil.wippe"
        case .trampolin: return "teil.trampolin"
        case .weiche: return "teil.weiche"
        case .band: return "teil.band"
        case .klangbrett: return "teil.klangbrett"
        }
    }

    /// Aufzählung im Satz: „Klangbrett und Wippe“.
    static func liste(_ teile: [Bauteil]) -> String {
        ListFormatter.localizedString(byJoining: teile.map { NSLocalizedString("teil." + $0.rawValue, comment: "") })
    }
}

enum Liedbuch {
    static func titel(_ lied: String) -> LocalizedStringKey {
        switch lied {
        case "entchen": return "lied.entchen"
        case "twinkle": return "lied.twinkle"
        case "jakob": return "lied.jakob"
        case "freude": return "lied.freude"
        case "haenschen": return "lied.haenschen"
        default: return "lied.unbekannt"
        }
    }
}

enum Weltwort {
    static func name(_ welt: Int) -> LocalizedStringKey {
        switch welt {
        case 2: return "welt.name.2"
        case 3: return "welt.name.3"
        default: return "welt.name.1"
        }
    }

    static func teile(_ welt: Int) -> LocalizedStringKey {
        switch welt {
        case 2: return "welt.teile.2"
        case 3: return "welt.teile.3"
        default: return "welt.teile.1"
        }
    }

    static func lockruf(_ welt: Int) -> LocalizedStringKey {
        welt == 3 ? "welt.lockruf.3" : "welt.lockruf.2"
    }
}
