import SwiftUI
import SwiftData
import StudioKit

/// Detail einer Abrechnung: Stammdaten, Positionsliste, Scan/PDF-Vorbefüllung,
/// Einstieg in den Prüfbericht.
struct AbrechnungDetailView: View {
    @Environment(\.modelContext) private var context
    let abrechnung: Abrechnung

    @State private var showEdit = false
    @State private var showPositionEditor = false
    @State private var positionZumBearbeiten: Kostenposition?
    @State private var showScanImport = false

    private var sortiertePositionen: [Kostenposition] {
        abrechnung.positionen.sorted { $0.sortOrder < $1.sortOrder }
    }

    var body: some View {
        List {
            stammdatenSection
            positionenSection
            berichtSection
        }
        .navigationTitle(abrechnung.titel)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("detail.bearbeiten") { showEdit = true }
            }
        }
        .sheet(isPresented: $showEdit) {
            NavigationStack { AbrechnungFormView(abrechnung: abrechnung) }
        }
        .sheet(isPresented: $showPositionEditor) {
            NavigationStack {
                PositionEditorView(abrechnung: abrechnung, position: nil)
            }
        }
        .sheet(item: $positionZumBearbeiten) { position in
            NavigationStack {
                PositionEditorView(abrechnung: abrechnung, position: position)
            }
        }
        .sheet(isPresented: $showScanImport) {
            NavigationStack { ScanImportView(abrechnung: abrechnung) }
        }
    }

    private var stammdatenSection: some View {
        Section("detail.section.stammdaten") {
            LabeledContent("detail.zeitraum",
                           value: "\(Format.datumKurz(abrechnung.zeitraumBeginn)) – \(Format.datumKurz(abrechnung.zeitraumEnde))")
            LabeledContent("detail.zugang", value: Format.datum(abrechnung.zugangsdatum))
            LabeledContent("detail.wohnflaeche",
                           value: "\(Format.zahl(Decimal(abrechnung.wohnflaeche), nachkommastellen: 0)) m²")
            if let geleistet = abrechnung.vorauszahlungenGeleistet {
                LabeledContent("detail.vz.geleistet", value: Format.eur(geleistet))
            }
            if let abgezogen = abrechnung.vorauszahlungenAbgezogen {
                LabeledContent("detail.vz.abgezogen", value: Format.eur(abgezogen))
            }
        }
    }

    private var positionenSection: some View {
        Section {
            if sortiertePositionen.isEmpty {
                Text("detail.positionen.empty")
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }
            ForEach(sortiertePositionen) { position in
                Button {
                    positionZumBearbeiten = position
                } label: {
                    PositionRow(position: position)
                }
                .foregroundStyle(.primary)
            }
            .onDelete(perform: deletePositionen)

            Button {
                showPositionEditor = true
            } label: {
                Label("detail.position.add", systemImage: "plus.circle")
            }
            .accessibilityIdentifier("detail.position.add")

            Button {
                showScanImport = true
            } label: {
                Label("detail.scan", systemImage: "doc.viewfinder")
            }
            .accessibilityIdentifier("detail.scan")
        } header: {
            Text("detail.section.positionen")
        } footer: {
            Text("detail.positionen.hinweis")
        }
    }

    private var berichtSection: some View {
        Section {
            NavigationLink {
                PruefberichtView(abrechnung: abrechnung)
            } label: {
                Label("detail.bericht", systemImage: "checkmark.seal")
                    .font(.studioHeadline)
            }
            .accessibilityIdentifier("detail.bericht")
        } footer: {
            Text("detail.bericht.hinweis")
        }
    }

    private func deletePositionen(at offsets: IndexSet) {
        let positionen = sortiertePositionen
        for index in offsets {
            context.delete(positionen[index])
        }
        try? context.save()
    }
}

private struct PositionRow: View {
    let position: Kostenposition

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(position.bezeichnung)
                    .font(.studioBody)
                if let kategorie = position.kategorie {
                    Text(LocalizedStringKey(kategorie.titelKey))
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(Format.eur(position.mieteranteil))
                .font(.studioBody)
        }
    }
}
