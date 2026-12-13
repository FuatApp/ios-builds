import MurmelCore
import SwiftUI

/// Blätter des Freien Bauens.
enum Wiesenblatt: String, Identifiable {
    case versand, regal
    var id: String { rawValue }
}

/// Auf dem iPad so groß wie eine Seite, damit Karte und beide Knöpfe ohne Scrollen zu sehen sind (ab iOS 18).
struct Seitengross: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.presentationSizing(.page)
        } else {
            content
        }
    }
}

/// Bahn verschicken: Vorschau der Karte, Link, Karte als Bild.
struct Versandblatt: View {
    let teile: [Setzling]
    @Environment(\.dismiss) private var schliessen
    @State private var fertig: Versandstueck?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let fertig {
                        inhalt(fertig)
                    } else {
                        ProgressView().frame(height: 360)
                    }
                }
                .padding(20)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .foregroundStyle(Werkfarben.werkbank.tintenFarbe)
            .background(Papiergrund(welt: 1))
            .navigationTitle(Text("versand.titel"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("schrank.fertig") { schliessen() }
                        .accessibilityIdentifier("versand.fertig")
                }
            }
        }
        .tint(Werkfarben.werkbank.akzentFarbe)
        .task {
            let bahn = teile
            fertig = await Task.detached(priority: .userInitiated) {
                let gruss = Grusskarte(teile: bahn)
                return Versandstueck(adresse: gruss.adresse, bild: Image(uiImage: gruss.bild()))
            }.value
        }
    }

    @ViewBuilder
    private func inhalt(_ stueck: Versandstueck) -> some View {
        stueck.bild
            .resizable()
            .aspectRatio(Grusskarte.mass.width / Grusskarte.mass.height, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Werkfarben.werkbank.nussFarbe.opacity(0.6), lineWidth: 1.5))
            .frame(maxWidth: 360)
            .accessibilityElement()
            .accessibilityLabel(Text("versand.karte.bild"))
            .accessibilityIdentifier("versand.karte")
        if let adresse = stueck.adresse {
            ShareLink(item: adresse, subject: Text("gruss.titel"), message: Text("versand.nachricht"),
                      preview: SharePreview(Text("gruss.titel"), image: stueck.bild)) {
                Label("versand.link", systemImage: "link").frame(maxWidth: .infinity)
            }
            .buttonStyle(Holzknopf(gross: true))
            .accessibilityIdentifier("versand.link")
        } else {
            hinweis(Text(verbatim: String(format: String(localized: "versand.zugross"), Bahnbrief.hoechstzahl)))
                .accessibilityIdentifier("versand.zugross")
        }
        ShareLink(item: stueck.bild, preview: SharePreview(Text("gruss.titel"), image: stueck.bild)) {
            Label("versand.bild", systemImage: "photo").frame(maxWidth: .infinity)
        }
        .buttonStyle(Holzknopf())
        .accessibilityIdentifier("versand.bild")
        if stueck.adresse != nil { hinweis(Text("versand.erklaerung")) }
        if !Bahnpost.proTeile(teile).isEmpty {
            hinweis(Text(verbatim: String(format: String(localized: "versand.pro"), Teilnamen.liste(Bahnpost.proTeile(teile)))))
                .accessibilityIdentifier("versand.pro")
        }
    }

    private func hinweis(_ text: Text) -> some View {
        text.font(.werk(.footnote))
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Fertig gezeichnete Karte samt Link (`nil`, wenn die Bahn für einen Link zu groß ist).
struct Versandstueck: Sendable {
    let adresse: URL?
    let bild: Image
}

/// Bahnregal: eigene und geschickte Bahnen nebeneinander. Antippen spielt vor.
struct Regalblatt: View {
    /// Was gerade auf dem Brett steht (zum Ablegen).
    let jetzige: [Setzling]
    @EnvironmentObject private var buch: Werkbuch
    @EnvironmentObject private var halle: Hallendienst
    @Environment(\.dismiss) private var schliessen
    @State private var regalVoll = false
    @State private var wegdamit: UUID?

    private var nichtsAbzulegen: Bool { jetzige.isEmpty || buch.liegtImRegal(jetzige) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Button {
                        if !buch.insRegal(jetzige, herkunft: .werkbank) { regalVoll = true }
                    } label: {
                        Label("regal.ablegen", systemImage: "tray.and.arrow.down").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(Holzknopf())
                    .disabled(nichtsAbzulegen)
                    .opacity(nichtsAbzulegen ? 0.5 : 1)
                    .accessibilityIdentifier("regal.ablegen")
                    if buch.regal.isEmpty {
                        Text("regal.leer")
                            .font(.werk(.body))
                            .multilineTextAlignment(.center)
                            .padding(.top, 30)
                            .accessibilityIdentifier("regal.leer")
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 14)], spacing: 14) {
                        ForEach(buch.regal) { fach in regalfach(fach) }
                    }
                }
                .padding(20)
            }
            .foregroundStyle(Werkfarben.werkbank.tintenFarbe)
            .background(Papiergrund(welt: 1))
            .navigationTitle(Text("regal.titel"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("schrank.fertig") { schliessen() }
                        .accessibilityIdentifier("regal.fertig")
                }
            }
            .alert(Text("regal.voll"), isPresented: $regalVoll) { Button("wiese.ok", role: .cancel) {} }
            .confirmationDialog(Text("regal.weg.frage"),
                                isPresented: Binding(get: { wegdamit != nil }, set: { if !$0 { wegdamit = nil } }),
                                titleVisibility: .visible) {
                Button("regal.weg", role: .destructive) {
                    if let id = wegdamit { buch.ausRegal(id) }
                    wegdamit = nil
                }
            }
        }
        .tint(Werkfarben.werkbank.akzentFarbe)
    }

    private func regalfach(_ fach: Regalbahn) -> some View {
        VStack(spacing: 4) {
            Button { halle.vorlegen(fach) } label: {
                VStack(spacing: 6) {
                    Canvas { ctx, flaeche in
                        var szene = Brettszene(plan: Wiesenbrett.plan)
                        szene.gesetzt = fach.teile
                        ctx.withCGContext { cg in
                            Zeichenwerk.zeichne(cg, rahmen: CGRect(origin: .zero, size: flaeche), szene: szene)
                        }
                    }
                    .aspectRatio(CGFloat(Rollwerk.breite / Rollwerk.hoehe), contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Werkfarben.werkbank.nussFarbe, lineWidth: 2))
                    Text(fach.herkunft == .post ? LocalizedStringKey("regal.post") : LocalizedStringKey("regal.eigene"))
                        .font(.werk(.footnote, .semibold))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("regal.fach")
            Button { wegdamit = fach.id } label: {
                Image(systemName: "trash").frame(width: 60, height: 44)
            }
            .accessibilityLabel(Text("regal.weg"))
        }
    }
}
