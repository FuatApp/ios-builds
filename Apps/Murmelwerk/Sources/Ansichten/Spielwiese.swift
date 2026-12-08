import MurmelCore
import SwiftUI

/// Freies Bauen: keine Aufgabe, acht Glocken der C-Dur-Leiter, unbegrenzter Vorrat.
/// Gratis mit Rampe, Bogen, Trichter, Trampolin; Pro mit allen acht Teilen und Video-Export.
struct Spielwiese: View {
    @EnvironmentObject private var halle: Hallendienst
    @EnvironmentObject private var buch: Werkbuch
    @EnvironmentObject private var kasse: Freischalter
    @EnvironmentObject private var regler: Werkstattregler
    @StateObject private var runde: Tischrunde
    @State private var brettRahmen: CGRect = .zero
    @State private var dreht = false
    @State private var film: URL?
    @State private var standbild: Image?
    @State private var panne = false

    static let wiesenplan: Bahnplan = {
        let glocken = (0..<8).map { i in
            Bahnplan.Glocke(x: 52 + Double(i) * 36, y: 300 - Double(i) * 18 + (i % 2 == 0 ? 0 : 24), ton: i)
        }
        return Bahnplan(id: "wiese", welt: 1, nr: 0,
                        start: .init(x: 46, y: 568, vx: 60, vy: 0, murmeln: [0, 1, 2]),
                        schalen: [.init(x: 70, y: 24, farbe: -1), .init(x: 290, y: 24, farbe: -1)],
                        glocken: glocken)
    }()

    /// Für das Store-Bild: drei Murmeln, vier Glocken, beide Schalen (gerechnet mit tools/murmel_sim.py).
    static let vorfuehrmaschine: [Setzling] = [
        Setzling(teil: .trichter, x: 90, y: 240, dreh: 7),
        Setzling(teil: .rampe, x: 170, y: 410, dreh: 13),
        Setzling(teil: .rampe, x: 170, y: 190, dreh: 2),
        Setzling(teil: .trampolin, x: 310, y: 140, dreh: 18),
    ]

    init(gemerkt: [Setzling]) {
        let alle = Bauteil.allCases
        let stuecke = gemerkt.map { teil in
            Werkstueck(vorrat: alle.firstIndex(of: teil.teil) ?? 0, teil: teil)
        }
        _runde = StateObject(wrappedValue: Tischrunde(plan: Spielwiese.wiesenplan, wiesenTeile: alle, gemerkt: stuecke))
    }

    private let farben = Werkfarben.werkbank

    var body: some View {
        VStack(spacing: 8) {
            Brettansicht(runde: runde)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 8)
            leiste
            vorratsleiste
        }
        .coordinateSpace(name: "werktisch")
        .onPreferenceChange(BrettRahmenSchluessel.self) { brettRahmen = $0 }
        .background(Papiergrund(welt: 1))
        .navigationTitle(Text("wiese.titel"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let standbild {
                    ShareLink(item: standbild, preview: SharePreview("wiese.titel", image: standbild)) {
                        Image(systemName: "photo")
                    }
                    .accessibilityLabel(Text("wiese.bild"))
                    .accessibilityIdentifier("wiese.bild")
                }
                Button(action: videoMachen) {
                    if dreht { ProgressView() } else { Image(systemName: kasse.istPro ? "film" : "film.badge.plus") }
                }
                .disabled(dreht || runde.stuecke.isEmpty)
                .accessibilityLabel(Text("wiese.video"))
                .accessibilityIdentifier("wiese.video")
            }
        }
        .sheet(item: Binding(get: { film.map(Filmrolle.init) }, set: { film = $0?.url })) { rolle in
            Filmblatt(url: rolle.url)
        }
        .alert(Text("wiese.panne"), isPresented: $panne) { Button("wiese.ok", role: .cancel) {} }
        .onAppear {
            runde.orgel = halle.orgel
            runde.regler = regler
            if Schaubild.szene == "wiese" && runde.stuecke.isEmpty {
                runde.vorfuehren(Spielwiese.vorfuehrmaschine)
                runde.los()
                runde.vorspulen(sekunden: 2.5)
                runde.einfrieren()
            }
            neuesStandbild()
        }
        .onChange(of: runde.stuecke) { _, neu in
            buch.merkeWiese(neu.map(\.teil))
            neuesStandbild()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("wiese.root")
    }

    private var erlaubt: Set<Bauteil> { kasse.istPro ? Set(Bauteil.allCases) : Set(Bauteil.werkbankSatz) }

    private var leiste: some View {
        HStack(spacing: 10) {
            knopf("arrow.uturn.backward", "tisch.zurueck", runde.kannRueckgaengig) { runde.rueckgaengig() }
            knopf("rotate.left", "tisch.drehen.links", runde.auswahl != nil) { runde.drehe(1) }
            knopf("rotate.right", "tisch.drehen.rechts", runde.auswahl != nil) { runde.drehe(-1) }
            knopf("trash", "tisch.abraeumen", !runde.stuecke.isEmpty) { runde.abraeumen() }
            Button {
                switch runde.gang {
                case .bauen: runde.los()
                default: runde.anhalten()
                }
            } label: {
                Label(runde.gang == .bauen ? LocalizedStringKey("tisch.los") : LocalizedStringKey("tisch.halt"),
                      systemImage: runde.gang == .bauen ? "play.fill" : "stop.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(Holzknopf(gross: true))
            .accessibilityIdentifier("wiese.los")
        }
        .padding(.horizontal, 12)
    }

    private func knopf(_ bild: String, _ kennung: String, _ aktiv: Bool, _ tun: @escaping () -> Void) -> some View {
        Button(action: tun) {
            Image(systemName: bild)
                .font(.werk(.title3, .semibold))
                .frame(width: 44, height: 44)
                .background(Circle().fill(farben.papierFarbe))
                .overlay(Circle().stroke(farben.nussFarbe, lineWidth: 2))
        }
        .foregroundStyle(farben.tintenFarbe)
        .disabled(!aktiv || runde.gang != .bauen)
        .opacity(aktiv && runde.gang == .bauen ? 1 : 0.4)
        .accessibilityLabel(Text(LocalizedStringKey(kennung)))
    }

    private var vorratsleiste: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Array(Bauteil.allCases.enumerated()), id: \.offset) { platz, teil in
                    fach(platz: platz, teil: teil, frei: erlaubt.contains(teil))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .frame(height: 92)
        .background(farben.holzFarbe.opacity(0.35))
    }

    private func fach(platz: Int, teil: Bauteil, frei: Bool) -> some View {
        let gewaehlt = runde.vorratWahl == platz
        return ZStack(alignment: .topTrailing) {
            VStack(spacing: 2) {
                Teilbild(teil: teil, ton: teil == .klangbrett ? 4 : nil)
                    .frame(width: 64, height: 50)
                Text(Teilnamen.name(teil))
                    .font(.werk(.caption2, .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 76, height: 76)
            .opacity(frei ? 1 : 0.4)
            if !frei {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11, weight: .bold))
                    .padding(5)
            }
        }
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(farben.papierFarbe))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(gewaehlt ? farben.akzentFarbe : farben.nussFarbe.opacity(0.5), lineWidth: gewaehlt ? 3 : 1.5))
        .foregroundStyle(farben.tintenFarbe)
        .contentShape(Rectangle())
        .onTapGesture {
            guard frei else {
                halle.kasseOffen = true
                return
            }
            runde.vorratWahl = gewaehlt ? nil : platz
        }
        .gesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .named("werktisch"))
                .onChanged { wert in
                    guard frei else { return }
                    runde.zeigeGeist(platz: platz, bei: brettPunkt(wert.location))
                }
                .onEnded { wert in
                    guard frei, let ziel = brettPunkt(wert.location) else {
                        runde.zeigeGeist(platz: platz, bei: nil)
                        return
                    }
                    runde.setze(platz: platz, bei: ziel)
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(Teilnamen.name(teil)))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("wiese.vorrat.\(platz)")
    }

    private func brettPunkt(_ ort: CGPoint) -> (Double, Double)? {
        guard brettRahmen.width > 0, brettRahmen.contains(ort) else { return nil }
        return Zeichenwerk.brettPunkt(ort, in: brettRahmen)
    }

    private func neuesStandbild() {
        var szene = Brettszene(plan: runde.plan)
        szene.gesetzt = runde.gesetzt
        standbild = Image(uiImage: Bandaufnahme.standbild(szene))
    }

    private func videoMachen() {
        guard kasse.istPro else {
            halle.kasseOffen = true
            return
        }
        dreht = true
        let plan = runde.plan
        let teile = runde.gesetzt
        Task {
            do {
                film = try await Bandaufnahme.drehen(plan: plan, gesetzt: teile)
            } catch {
                panne = true
            }
            dreht = false
        }
    }
}

struct Filmrolle: Identifiable {
    let url: URL
    var id: URL { url }
}

/// Fertiges Video: teilen (Fotos sichern geht über das Teilen-Menü).
struct Filmblatt: View {
    let url: URL
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "film.stack")
                .font(.system(size: 54, weight: .semibold, design: .rounded))
                .foregroundStyle(Werkfarben.werkbank.akzentFarbe)
            Text("wiese.video.fertig")
                .font(.werk(.title2, .bold))
                .multilineTextAlignment(.center)
            ShareLink(item: url) {
                Label("wiese.video.teilen", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(Holzknopf(gross: true))
            Button("wiese.ok") { schliessen() }
                .font(.werk(.headline))
        }
        .padding(28)
        .foregroundStyle(Werkfarben.werkbank.tintenFarbe)
        .presentationDetents([.medium])
        .background(Papiergrund(welt: 1))
    }
}
