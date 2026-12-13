import MurmelCore
import SwiftUI

/// Vorspiel einer Bahn, die per Link kam oder im Regal lag: spielt sofort los und lässt sich übernehmen.
/// Liegt als Schicht über der ganzen Halle (kein Blatt), damit ein Link nie an einem offenen Blatt scheitert.
struct Vorspiel: View {
    let stueck: Vorspielstueck

    var body: some View {
        Group {
            switch stueck.inhalt {
            case .bahn(let teile): Bahnvorspiel(teile: teile, herkunft: stueck.herkunft)
            case .mangel(let mangel): Mangelzettel(mangel: mangel)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Werkfarben.werkbank.tintenFarbe)
        .background(Papiergrund(welt: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("vorspiel.root")
    }
}

private struct Bahnvorspiel: View {
    let teile: [Setzling]
    let herkunft: Vorspielstueck.Herkunft
    @StateObject private var runde: Tischrunde
    @EnvironmentObject private var halle: Hallendienst
    @EnvironmentObject private var buch: Werkbuch
    @EnvironmentObject private var kasse: Freischalter
    @EnvironmentObject private var regler: Werkstattregler
    @Environment(Litfass.self) private var litfass
    @State private var abgelegt = false
    @State private var regalVoll = false
    @State private var angespielt = false

    init(teile: [Setzling], herkunft: Vorspielstueck.Herkunft) {
        self.teile = teile
        self.herkunft = herkunft
        let alle = Bauteil.allCases
        let stuecke = teile.map { Werkstueck(vorrat: alle.firstIndex(of: $0.teil) ?? 0, teil: $0) }
        _runde = StateObject(wrappedValue: Tischrunde(plan: Wiesenbrett.plan, wiesenTeile: alle, gemerkt: stuecke))
    }

    private var proTeile: [Bauteil] { kasse.istPro ? [] : Bahnpost.proTeile(teile) }
    private var gratisRest: [Setzling] { Bahnpost.ohneProTeile(teile) }
    /// Bezahlseite oder Werbevideo liegen davor.
    private var verdeckt: Bool { halle.kasseOffen || litfass.laeuftGerade }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 14) {
                    kopf
                    Brettansicht(runde: runde, raster: false)
                        .allowsHitTesting(false)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Werkfarben.werkbank.nussFarbe, lineWidth: 3))
                        .frame(height: max(260, geo.size.height * 0.54))
                    knoepfe
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .alert(Text("regal.voll"), isPresented: $regalVoll) { Button("wiese.ok", role: .cancel) {} }
        .onAppear {
            runde.orgel = halle.orgel
            runde.regler = regler
            abspielenWennFrei()
            if Schaubild.szene == "post" {
                runde.vorspulen(sekunden: Schaubild.postSekunden)
                runde.einfrieren()
            }
        }
        .onChange(of: verdeckt) { _, jetzt in
            if jetzt { runde.anhalten() } else { abspielenWennFrei() }
        }
        .onDisappear { runde.anhalten() }
    }

    /// Einmal von selbst, sobald nichts mehr davor liegt.
    private func abspielenWennFrei() {
        guard !angespielt, !verdeckt else { return }
        angespielt = true
        runde.los()
    }

    private var kopf: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(herkunft == .post ? LocalizedStringKey("vorspiel.titel") : LocalizedStringKey("vorspiel.titel.regal"))
                    .font(.werk(.title2, .heavy))
                    .accessibilityIdentifier("vorspiel.titel")
                if herkunft == .post {
                    Text("vorspiel.zeile").font(.werk(.subheadline))
                }
            }
            Spacer(minLength: 8)
            Vorspielkreuz()
        }
    }

    private var knoepfe: some View {
        VStack(spacing: 12) {
            abspielknopf
            if proTeile.isEmpty {
                weiterbauknopf("vorspiel.weiterbauen", teile)
            } else if !kasse.geprueft {
                // Kaufstand noch unklar (App eben erst per Link gestartet): niemandem Pro anbieten, der es schon hat.
                ProgressView().frame(minHeight: 56)
            } else {
                Text(verbatim: String(format: String(localized: "vorspiel.pro"), Teilnamen.liste(proTeile)))
                    .font(.werk(.subheadline))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("vorspiel.pro")
                if !gratisRest.isEmpty {
                    weiterbauknopf("vorspiel.ohne", gratisRest)
                }
                Button { halle.kasseOffen = true } label: {
                    Text("karte.pro.ansehen").frame(maxWidth: .infinity)
                }
                .buttonStyle(Holzknopf())
                .accessibilityIdentifier("vorspiel.kasse")
            }
            if herkunft == .post {
                ablageknopf
                Text("vorspiel.stumm")
                    .font(.werk(.footnote))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !buch.wiese.isEmpty {
                Text("vorspiel.sicher")
                    .font(.werk(.footnote))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var abspielknopf: some View {
        let rollt = runde.gang == .rollen
        return Button {
            runde.anhalten()
            if !rollt { runde.los() }
        } label: {
            Label(rollt ? LocalizedStringKey("tisch.halt") : LocalizedStringKey("vorspiel.nochmal"),
                  systemImage: rollt ? "stop.fill" : "play.fill")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(Holzknopf())
        .accessibilityIdentifier("vorspiel.abspielen")
    }

    private var ablageknopf: some View {
        Button {
            if buch.insRegal(teile, herkunft: .post) { abgelegt = true } else { regalVoll = true }
        } label: {
            Label(abgelegt ? LocalizedStringKey("vorspiel.abgelegt") : LocalizedStringKey("vorspiel.ablegen"),
                  systemImage: abgelegt ? "checkmark" : "tray.and.arrow.down")
                .font(.werk(.headline))
                .frame(minHeight: 44)
        }
        .disabled(abgelegt)
        .accessibilityIdentifier("vorspiel.ablegen")
    }

    private func weiterbauknopf(_ titel: LocalizedStringKey, _ auswahl: [Setzling]) -> some View {
        Button {
            var fach: UUID?
            // Nur wer die ganze Bahn übernimmt, holt sie aus dem Regal; sonst bleibt das Original liegen.
            if case .regal(let id) = herkunft, auswahl == teile { fach = id }
            // Wer nur einen Teil übernimmt, findet das geschickte Original im Regal; ist es voll, sagt die App das vorher.
            guard buch.weiterbauen(auswahl, ausFach: fach, original: auswahl == teile ? nil : teile) else {
                regalVoll = true
                return
            }
            halle.zurWiese()
        } label: {
            Label(titel, systemImage: "hammer").frame(maxWidth: .infinity)
        }
        .buttonStyle(Holzknopf(gross: true))
        .accessibilityIdentifier("vorspiel.weiterbauen")
    }
}

/// Der Link ließ sich nicht lesen: sagen, woran es liegt, und was hilft.
private struct Mangelzettel: View {
    let mangel: Bahnbrief.Mangel
    @EnvironmentObject private var halle: Hallendienst

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Spacer()
                Vorspielkreuz()
            }
            Spacer()
            Image(systemName: "envelope.badge")
                .font(.system(size: 54, weight: .semibold, design: .rounded))
                .foregroundStyle(Werkfarben.werkbank.akzentFarbe)
                .accessibilityHidden(true)
            Text(mangel == .neuereFassung ? LocalizedStringKey("vorspiel.neuer") : LocalizedStringKey("vorspiel.kaputt"))
                .font(.werk(.title3, .semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("vorspiel.mangel")
            Button { halle.vorspiel = nil } label: {
                Text("wiese.ok").frame(maxWidth: .infinity)
            }
            .buttonStyle(Holzknopf(gross: true))
            .accessibilityIdentifier("vorspiel.ok")
            Spacer()
        }
        .padding(20)
        .frame(maxWidth: 460)
    }
}

private struct Vorspielkreuz: View {
    @EnvironmentObject private var halle: Hallendienst

    var body: some View {
        Button { halle.vorspiel = nil } label: {
            Image(systemName: "xmark")
                .font(.werk(.headline, .bold))
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(Text("kasse.schliessen"))
        .accessibilityIdentifier("vorspiel.zu")
    }
}
