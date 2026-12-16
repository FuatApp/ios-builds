import SwiftUI
import StudioKit

/// Tab 2 „Wissen" (FREE — Vertrauen ist Akquise): der komplette BetrKV-Katalog
/// durchblätterbar + durchsuchbar. Kern-Loop 2: Kostenarten verstehen.
struct WissenView: View {
    /// Nur die Übersicht trägt den Werbeplatz (Gratisversion); Detailseiten nie.
    var werbeplatzAktiv = false
    @State private var suchtext = ""

    private func gefiltert(_ kategorien: [BetrKVKategorie]) -> [BetrKVKategorie] {
        let query = suchtext.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return kategorien }
        return kategorien.filter {
            $0.titel.lowercased().contains(query)
                || $0.erklaerung.lowercased().contains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(gefiltert(BetrKVKatalog.umlagefaehige)) { kategorie in
                        zeile(kategorie)
                    }
                } header: {
                    Text("katalog.section.umlagefaehig")
                } footer: {
                    Text("wissen.umlagefaehig.hinweis")
                }

                Section {
                    ForEach(gefiltert(BetrKVKatalog.nichtUmlagefaehige)) { kategorie in
                        zeile(kategorie)
                    }
                } header: {
                    Text("katalog.section.nichtUmlagefaehig")
                } footer: {
                    // RDG-Disclaimer auch im Wissens-Teil.
                    Text("rdg.disclaimer")
                }
            }
            .searchable(text: $suchtext, prompt: Text("katalog.suche"))
            .navigationTitle("wissen.title")
            .safeAreaInset(edge: .bottom, spacing: 0) {
                WerbeStreifen(aktiv: werbeplatzAktiv)
            }
        }
    }

    private func zeile(_ kategorie: BetrKVKategorie) -> some View {
        NavigationLink {
            KategorieDetailView(kategorie: kategorie)
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(LocalizedStringKey(kategorie.titelKey))
                    Text(kategorie.rechtsgrundlage)
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: kategorie.symbol)
            }
        }
        .accessibilityIdentifier("wissen.row.\(kategorie.id)")
    }
}

/// Detailseite einer Kategorie: Laien-Erklärung, typische Falle, Umlage-Status,
/// §35a-Einordnung, DMB-Referenzwert (mit Referenzjahr — Pflichtangabe!).
struct KategorieDetailView: View {
    let kategorie: BetrKVKategorie

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                    HStack(spacing: StudioSpacing.sm) {
                        UmlagestatusBadge(status: kategorie.umlagestatus)
                        Text(kategorie.rechtsgrundlage)
                            .font(.studioCaption)
                            .foregroundStyle(.secondary)
                    }
                    Text(LocalizedStringKey(kategorie.erklaerungKey))
                        .font(.studioBody)
                }
                .padding(.vertical, 4)
            }

            Section("kategorie.section.falle") {
                Text(LocalizedStringKey(kategorie.falleKey))
                    .font(.studioBody)
            }

            if let referenzwert = kategorie.referenzwert {
                Section {
                    LabeledContent("kategorie.referenzwert") {
                        Text("\(Format.zahl(referenzwert)) €/m²")
                    }
                } footer: {
                    Text("katalog.quelle.dmb")
                }
            }

            if kategorie.para35a != .nein {
                Section {
                    Label(LocalizedStringKey(para35aKey), systemImage: "eurosign.circle")
                        .font(.studioBody)
                } header: {
                    Text("kategorie.section.35a")
                } footer: {
                    Text("para35a.disclaimer")
                }
            }
        }
        .navigationTitle(Text(LocalizedStringKey(kategorie.titelKey)))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var para35aKey: String {
        switch kategorie.para35a {
        case .haushaltsnah: return "kategorie.35a.haushaltsnah"
        case .haushaltsnahTeilweise: return "kategorie.35a.teilweise"
        case .handwerker: return "kategorie.35a.handwerker"
        case .handwerkerNurMitLohnanteil: return "kategorie.35a.lohnanteil"
        case .einzelfall: return "kategorie.35a.einzelfall"
        case .nein: return ""
        }
    }
}
