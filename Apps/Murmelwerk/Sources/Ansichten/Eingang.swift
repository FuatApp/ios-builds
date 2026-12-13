import MurmelCore
import SwiftUI

/// Startseite: Schaukasten mit laufender Bahn, Weiterspielen, Welten, Freies Bauen, Werkzeugschrank.
struct Eingang: View {
    @EnvironmentObject private var halle: Hallendienst
    @EnvironmentObject private var buch: Werkbuch
    @EnvironmentObject private var kasse: Freischalter
    private let farben = Werkfarben.werkbank

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Spacer()
                Button {
                    halle.schrankOffen = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.werk(.title3, .semibold))
                        .padding(10)
                }
                .accessibilityLabel(Text("eingang.schrank"))
                .accessibilityIdentifier("eingang.schrank")
            }
            VStack(spacing: 4) {
                Text(verbatim: "Murmelwerk")
                    .font(.system(size: 44, weight: .heavy, design: .rounded))
                    .foregroundStyle(farben.tintenFarbe)
                Text("eingang.zeile")
                    .font(.werk(.headline))
                    .foregroundStyle(farben.tintenFarbe.opacity(0.75))
                    .multilineTextAlignment(.center)
            }
            Schaukasten()
                .frame(maxHeight: 300)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(farben.nussFarbe, lineWidth: 3))
                .padding(.horizontal, 40)
            VStack(spacing: 10) {
                Button {
                    if let plan = buch.naechstes(pro: kasse.istPro) { halle.pfad = [.karte, .tisch(plan.id)] }
                } label: {
                    Label("eingang.weiter", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(Holzknopf(gross: true))
                .accessibilityIdentifier("eingang.weiter")
                Button { halle.pfad = [.karte] } label: {
                    Label("eingang.welten", systemImage: "map")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(Holzknopf())
                .accessibilityIdentifier("eingang.welten")
                Button { halle.pfad = [.wiese] } label: {
                    Label("eingang.wiese", systemImage: "hammer")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(Holzknopf())
                .accessibilityIdentifier("eingang.wiese")
            }
            .frame(maxWidth: 420)
            .padding(.horizontal, 28)
            Spacer(minLength: 0)
            // Unter einer vorgespielten Bahn läuft kein Banner weiter.
            if halle.vorspiel == nil { LitfassStreifen(ort: .eingang) }
        }
        .background(Papiergrund(welt: 1))
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("eingang.root")
    }
}

/// Endlos laufende Vorführbahn (Level 1-07 mit Referenzlösung), stumm.
struct Schaukasten: View {
    @StateObject private var runde: Tischrunde

    init() {
        let plan = Levelregal.plan("w1-07") ?? Levelregal.alle.first
            ?? Bahnplan(id: "leer", welt: 1, nr: 0, start: .init(x: 180, y: 560, vx: 40, vy: 0, murmeln: [0]))
        let stuecke = plan.referenz.enumerated().map { Werkstueck(vorrat: plan.loesung[$0.offset].vorrat, teil: $0.element) }
        _runde = StateObject(wrappedValue: Tischrunde(plan: plan, gemerkt: stuecke))
    }

    var body: some View {
        Brettansicht(runde: runde, raster: false)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { if !Anlaufzettel.jetzt.probe || Anlaufzettel.jetzt.szene != nil { runde.los() } }
            .onChange(of: runde.gang) { _, gang in
                if case .fertig = gang {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        runde.anhalten()
                        runde.los()
                    }
                }
            }
    }
}

/// Papierfarbe der Welt mit feinem Korn (Papier.png, multipliziert).
struct Papiergrund: View {
    let welt: Int

    var body: some View {
        ZStack {
            Werkfarben.welt(welt).papierFarbe
            Image("Papier")
                .resizable(resizingMode: .tile)
                .blendMode(.multiply)
                .opacity(0.9)
        }
        .ignoresSafeArea()
    }
}

/// Knopf im Holzstil: Ahorn mit Nusskante, gedrückt etwas tiefer.
struct Holzknopf: ButtonStyle {
    var gross = false
    var farbe: Weltfarben = Werkfarben.werkbank

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.werk(gross ? .title3 : .headline, .bold))
            .foregroundStyle(farbe.tintenFarbe)
            .padding(.vertical, gross ? 16 : 12)
            .padding(.horizontal, 18)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(gross ? farbe.messingFarbe : farbe.holzFarbe)
                    .shadow(color: farbe.nussFarbe, radius: 0, x: 0, y: configuration.isPressed ? 1 : 4)
            )
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(farbe.nussFarbe, lineWidth: 2))
            .offset(y: configuration.isPressed ? 3 : 0)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}
