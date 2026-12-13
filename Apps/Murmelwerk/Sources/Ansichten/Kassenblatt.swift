import MurmelCore
import SwiftUI

/// Bezahlseite in der Spielgrafik: was Pro bringt, Preis als Einmalkauf, Kaufen, Wiederherstellen, Rechtliches.
struct Kassenblatt: View {
    @EnvironmentObject private var kasse: Freischalter
    @Environment(\.dismiss) private var schliessen

    static let datenschutz = URL(string: "https://fuatapp.github.io/appsjedewoche-legal/murmelwerk/privacy.html")!
    static let nutzung = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    Spacer()
                    Button { schliessen() } label: {
                        Image(systemName: "xmark")
                            .font(.werk(.headline, .bold))
                            .padding(10)
                    }
                    .accessibilityLabel(Text("kasse.schliessen"))
                    .accessibilityIdentifier("kasse.schliessen")
                }
                Text(verbatim: "Murmelwerk Pro")
                    .font(.system(size: 36, weight: .heavy, design: .rounded))
                Text("kasse.zeile")
                    .font(.werk(.headline))
                    .multilineTextAlignment(.center)
                    .opacity(0.8)
                teileband
                VStack(alignment: .leading, spacing: 12) {
                    vorzug("bell.fill", "kasse.vorzug.turm", Werkfarben.glockenturm)
                    vorzug("gearshape.2.fill", "kasse.vorzug.uhrwerk", Werkfarben.uhrwerk)
                    vorzug("hammer.fill", "kasse.vorzug.wiese", Werkfarben.werkbank)
                    vorzug("film.fill", "kasse.vorzug.video", Werkfarben.werkbank)
                    vorzug("nosign", "kasse.vorzug.ruhe", Werkfarben.werkbank)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Werkfarben.werkbank.papierFarbe))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Werkfarben.werkbank.nussFarbe, lineWidth: 2))
                preisblock
                if let meldung = kasse.meldung {
                    Text(meldung)
                        .font(.werk(.footnote))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Werkfarben.werkbank.akzentFarbe)
                }
                Button("kasse.wiederherstellen") { Task { await kasse.wiederherstellen() } }
                    .font(.werk(.subheadline, .semibold))
                    .disabled(kasse.beschaeftigt)
                    .accessibilityIdentifier("kasse.wiederherstellen")
                HStack(spacing: 18) {
                    Link(destination: Kassenblatt.nutzung) { Text("kasse.agb") }
                    Link(destination: Kassenblatt.datenschutz) { Text("kasse.datenschutz") }
                }
                .font(.werk(.footnote))
                Text("kasse.kleingedruckt")
                    .font(.werk(.caption2))
                    .multilineTextAlignment(.center)
                    .opacity(0.7)
            }
            .foregroundStyle(Werkfarben.werkbank.tintenFarbe)
            .padding(.horizontal, 22)
            .padding(.bottom, 24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(Papiergrund(welt: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("kasse.root")
        .onChange(of: kasse.istPro) { _, pro in if pro { schliessen() } }
        .task { await kasse.angebotLaden() }
    }

    private var teileband: some View {
        HStack(spacing: 6) {
            ForEach([Bauteil.klangbrett, .wippe, .band, .weiche], id: \.self) { teil in
                VStack(spacing: 2) {
                    Teilbild(teil: teil, ton: 5, welt: teil == .klangbrett || teil == .wippe ? 2 : 3)
                        .frame(width: 64, height: 44)
                    Text(Teilnamen.name(teil))
                        .font(.werk(.caption2, .semibold))
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func vorzug(_ bild: String, _ text: LocalizedStringKey, _ farben: Weltfarben) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: bild)
                .font(.werk(.headline, .bold))
                .foregroundStyle(farben.akzentFarbe)
                .frame(width: 26)
            Text(text)
                .font(.werk(.body))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var preisblock: some View {
        VStack(spacing: 8) {
            Text(verbatim: kasse.preisText ?? "—")
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .accessibilityIdentifier("kasse.preis")
            Text("kasse.einmalkauf")
                .font(.werk(.subheadline, .semibold))
                .opacity(0.8)
            Button {
                Task { await kasse.kaufen() }
            } label: {
                Group {
                    if kasse.beschaeftigt {
                        ProgressView()
                    } else {
                        Text("kasse.kaufen")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(Holzknopf(gross: true))
            .disabled(!kasse.kaufMoeglich)
            .accessibilityIdentifier("kasse.kaufen")
            if kasse.preisText == nil && kasse.meldung != nil {
                Button("kasse.neuladen") {
                    kasse.meldung = nil
                    Task { await kasse.angebotLaden() }
                }
                .font(.werk(.subheadline, .semibold))
                .frame(minHeight: 44)
                .accessibilityIdentifier("kasse.neuladen")
            }
        }
    }
}

/// Einstellungen: Ton, Haptik, Linkshänder-Leiste, Pro, Werbung (Gratis), Rechtliches.
struct Werkzeugschrank: View {
    /// Ergebnis von „Kauf wiederherstellen“, nur für diesen Schrank (keine alten Meldungen der Bezahlseite).
    @State private var abgleich: String?
    @EnvironmentObject private var regler: Werkstattregler
    @EnvironmentObject private var kasse: Freischalter
    @EnvironmentObject private var halle: Hallendienst
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $regler.ton) { Label("schrank.ton", systemImage: "speaker.wave.2") }
                        .accessibilityIdentifier("schrank.ton")
                    Toggle(isOn: $regler.haptik) { Label("schrank.haptik", systemImage: "hand.tap") }
                    Toggle(isOn: $regler.linkshaendig) { Label("schrank.links", systemImage: "hand.raised") }
                } header: {
                    Text("schrank.spiel")
                }
                Section {
                    if kasse.istPro {
                        Label("schrank.pro.aktiv", systemImage: "checkmark.seal.fill")
                    } else {
                        Button {
                            schliessen()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { halle.kasseOffen = true }
                        } label: {
                            Label("schrank.pro", systemImage: "star.circle")
                        }
                        .accessibilityIdentifier("schrank.pro")
                    }
                    Button("kasse.wiederherstellen") {
                        Task {
                            abgleich = nil
                            kasse.meldung = nil
                            await kasse.wiederherstellen()
                            abgleich = kasse.istPro ? nil : kasse.meldung
                            kasse.meldung = nil
                        }
                    }
                    if let abgleich {
                        Text(verbatim: abgleich)
                            .font(.werk(.footnote))
                            .accessibilityIdentifier("schrank.abgleich")
                    }
                } header: {
                    Text(verbatim: "Murmelwerk Pro")
                }
                if !kasse.istPro {
                    LitfassSchrankZeilen()
                }
                Section {
                    Link(destination: Kassenblatt.datenschutz) { Text("kasse.datenschutz") }
                    Link(destination: Kassenblatt.nutzung) { Text("kasse.agb") }
                    LabeledContent {
                        Text(verbatim: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                    } label: {
                        Text("schrank.version")
                    }
                } header: {
                    Text("schrank.recht")
                } footer: {
                    Text("schrank.fuss")
                }
            }
            .navigationTitle(Text("schrank.titel"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("schrank.fertig") { schliessen() }
                        .accessibilityIdentifier("schrank.fertig")
                }
            }
        }
        .tint(Color(Werkfarben.werkbank.akzent))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("schrank.root")
    }
}
