import MurmelCore
import SwiftUI

/// Weltkarte: drei Welten mit je 20 Leveln, Sterne je Level, gesperrte Welten mit Schloss.
struct Weltkarte: View {
    @EnvironmentObject private var halle: Hallendienst
    @EnvironmentObject private var buch: Werkbuch
    @EnvironmentObject private var kasse: Freischalter

    var body: some View {
        ScrollViewReader { leser in
            ScrollView {
                VStack(spacing: 22) {
                    ForEach(1...3, id: \.self) { welt in
                        Weltabschnitt(welt: welt)
                            .id(welt)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .onAppear {
                if let ziel = halle.blickAufWelt {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        withAnimation { leser.scrollTo(ziel, anchor: .top) }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) { if halle.vorspiel == nil { LitfassStreifen(ort: .weltkarte) } }
        .background(Papiergrund(welt: 1))
        .navigationTitle(Text("karte.titel"))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("karte.root")
    }
}

/// Eine Welt: Kopf mit Name und Sternen, Raster aus 20 Levelmarken, ggf. Sperrkarte.
struct Weltabschnitt: View {
    let welt: Int
    @EnvironmentObject private var halle: Hallendienst
    @EnvironmentObject private var buch: Werkbuch
    @EnvironmentObject private var kasse: Freischalter

    private var farben: Weltfarben { Werkfarben.welt(welt) }
    private var plaene: [Bahnplan] { Levelregal.welt(welt) }
    private var gesperrt: Bool { welt > 1 && !kasse.istPro }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Weltwort.name(welt))
                        .font(.werk(.title2, .heavy))
                    Text(Weltwort.teile(welt))
                        .font(.werk(.subheadline))
                        .opacity(0.75)
                }
                Spacer()
                Label {
                    Text(verbatim: "\(buch.sterneInWelt(welt))/\(plaene.count * 3)")
                } icon: {
                    Image(systemName: "star.fill")
                }
                .font(.werk(.headline, .bold))
                .foregroundStyle(farben.messingFarbe)
            }
            .foregroundStyle(farben.tintenFarbe)
            ZStack {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 10) {
                    ForEach(plaene) { plan in
                        Levelmarke(plan: plan, farben: farben)
                    }
                }
                .blur(radius: gesperrt ? 3 : 0)
                .allowsHitTesting(!gesperrt)
                if gesperrt { sperrkarte }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(farben.papierFarbe))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .stroke(halle.blickAufWelt == welt ? farben.akzentFarbe : farben.nussFarbe.opacity(0.4),
                    lineWidth: halle.blickAufWelt == welt ? 3 : 1.5))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("karte.welt.\(welt)")
    }

    private var sperrkarte: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.fill")
                .font(.system(size: 30, weight: .bold, design: .rounded))
            Text(Weltwort.lockruf(welt))
                .font(.werk(.headline))
                .multilineTextAlignment(.center)
            Button {
                halle.kasseOffen = true
            } label: {
                Text("karte.pro.ansehen")
            }
            .buttonStyle(Holzknopf(farbe: farben))
            .accessibilityIdentifier("karte.pro.\(welt)")
        }
        .foregroundStyle(farben.tintenFarbe)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(farben.papierFarbe.opacity(0.94)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(farben.messingFarbe, lineWidth: 2))
    }
}

struct Levelmarke: View {
    let plan: Bahnplan
    let farben: Weltfarben
    @EnvironmentObject private var halle: Hallendienst
    @EnvironmentObject private var buch: Werkbuch
    @EnvironmentObject private var kasse: Freischalter

    var body: some View {
        let offen = buch.offen(plan, pro: kasse.istPro)
        let sterne = buch.sterne(plan.id)
        Button {
            halle.pfad = [.karte, .tisch(plan.id)]
        } label: {
            VStack(spacing: 3) {
                ZStack {
                    Circle()
                        .fill(sterne > 0 ? farben.holzFarbe : farben.papierFarbe)
                    Circle()
                        .stroke(farben.nussFarbe, lineWidth: 2)
                    if offen {
                        Text(verbatim: "\(plan.nr)")
                            .font(.werk(.headline, .bold))
                    } else {
                        Image(systemName: "lock.fill").font(.werk(.caption))
                    }
                    if plan.melodie != nil {
                        Image(systemName: "music.note")
                            .font(.system(size: 10, weight: .bold))
                            .offset(x: 16, y: -16)
                            .foregroundStyle(farben.akzentFarbe)
                    }
                }
                .frame(width: 46, height: 46)
                HStack(spacing: 1) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: i < sterne ? "star.fill" : "star")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(i < sterne ? farben.messingFarbe : farben.nussFarbe.opacity(0.35))
                    }
                }
            }
            .foregroundStyle(farben.tintenFarbe)
            .opacity(offen ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .disabled(!offen)
        .accessibilityIdentifier("karte.level.\(plan.id)")
        .accessibilityLabel(Text(verbatim: "\(plan.welt)-\(plan.nr)"))
        .accessibilityValue(Text(verbatim: "\(sterne)"))
    }
}
