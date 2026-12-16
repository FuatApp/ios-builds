import SwiftUI
import SwiftData
import UIKit
import UniformTypeIdentifiers
import StudioKit

/// Scan/PDF-Import als VORBEFÜLLUNG: Abrechnung scannen (VisionKit) oder PDF wählen,
/// on-device OCR erkennt Kostenzeilen, der Nutzer wählt aus, welche übernommen
/// werden — jede Zeile bleibt danach im Positions-Editor korrigierbar.
/// Bewusst konservativ: nichts wird ungefragt gespeichert.
struct ScanImportView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let abrechnung: Abrechnung

    private enum Phase {
        case auswahl
        case erkennung
        case ergebnis
    }

    @State private var phase = Phase.auswahl
    @State private var showScanner = false
    @State private var showFileImporter = false
    @State private var erkannt: [AbrechnungOCR.ErkanntePosition] = []
    @State private var ausgewaehlt: Set<UUID> = []
    @State private var importFehler = false

    var body: some View {
        Group {
            switch phase {
            case .auswahl: auswahlView
            case .erkennung: erkennungView
            case .ergebnis: ergebnisView
            }
        }
        .navigationTitle("scan.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.cancel") { dismiss() }
            }
        }
        .fullScreenCover(isPresented: $showScanner) {
            DocumentScannerView { images in
                showScanner = false
                erkenne(images: images)
            } onCancel: {
                showScanner = false
            }
            .ignoresSafeArea()
        }
        .fileImporter(isPresented: $showFileImporter,
                      allowedContentTypes: [.pdf]) { result in
            switch result {
            case .success(let url):
                if let images = PDFImporter.renderPages(from: url) {
                    erkenne(images: images)
                } else {
                    importFehler = true
                }
            case .failure:
                importFehler = true
            }
        }
        .alert("scan.fehler.titel", isPresented: $importFehler) {
            Button("common.ok", role: .cancel) {}
        } message: {
            Text("scan.fehler.text")
        }
    }

    // MARK: Phasen

    private var auswahlView: some View {
        ScrollView {
            VStack(spacing: StudioSpacing.lg) {
                Image(systemName: "doc.viewfinder")
                    .font(.system(size: 48))
                    .foregroundStyle(.secondary)
                    .padding(.top, StudioSpacing.xl)
                Text("scan.intro")
                    .font(.studioBody)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                // Kamera-Scanner nur, wo VisionKit ihn unterstützt (nicht im Simulator).
                if DocumentScannerView.isSupported {
                    Button {
                        showScanner = true
                    } label: {
                        Label("scan.kamera", systemImage: "camera.viewfinder")
                    }
                    .buttonStyle(.studio)
                    .accessibilityIdentifier("scan.kamera")
                }

                Button {
                    showFileImporter = true
                } label: {
                    Label("scan.pdf", systemImage: "doc.badge.arrow.up")
                }
                .buttonStyle(.studioSecondary)
                .accessibilityIdentifier("scan.pdf")

                Label("scan.privacy", systemImage: "iphone.and.arrow.forward")
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }
            .padding(StudioSpacing.lg)
        }
    }

    private var erkennungView: some View {
        VStack(spacing: StudioSpacing.md) {
            ProgressView()
            Text("scan.laeuft")
                .font(.studioCaption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var ergebnisView: some View {
        List {
            Section {
                if erkannt.isEmpty {
                    Text("scan.keineZeilen")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                }
                ForEach(erkannt) { zeile in
                    Button {
                        toggle(zeile.id)
                    } label: {
                        HStack {
                            Image(systemName: ausgewaehlt.contains(zeile.id)
                                  ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(.tint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(zeile.bezeichnung)
                                    .font(.studioBody)
                                    .lineLimit(1)
                                if let id = zeile.kategorieID,
                                   let kategorie = BetrKVKatalog.kategorie(id: id) {
                                    Text(LocalizedStringKey(kategorie.titelKey))
                                        .font(.studioCaption)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("scan.kategorieOffen")
                                        .font(.studioCaption)
                                        .foregroundStyle(.orange)
                                }
                            }
                            Spacer()
                            Text(Format.eur(zeile.betrag))
                        }
                    }
                    .foregroundStyle(.primary)
                }
            } header: {
                Text("scan.ergebnis.header")
            } footer: {
                Text("scan.ergebnis.hinweis")
            }

            Section {
                Button {
                    uebernehmen()
                } label: {
                    Text("scan.uebernehmen \(ausgewaehlt.count)")
                        .frame(maxWidth: .infinity)
                }
                .disabled(ausgewaehlt.isEmpty)
                .accessibilityIdentifier("scan.uebernehmen")
            }
        }
    }

    // MARK: Logik

    private func erkenne(images: [UIImage]) {
        phase = .erkennung
        Task {
            var alle: [AbrechnungOCR.ErkanntePosition] = []
            for image in images {
                let zeilen = await AbrechnungOCR.recognize(in: image)
                alle.append(contentsOf: zeilen)
            }
            await MainActor.run {
                erkannt = alle
                // Nur Zeilen mit erkannter Kategorie vor-anhaken — konservativ.
                ausgewaehlt = Set(alle.filter { $0.kategorieID != nil }.map(\.id))
                phase = .ergebnis
            }
        }
    }

    private func toggle(_ id: UUID) {
        if ausgewaehlt.contains(id) {
            ausgewaehlt.remove(id)
        } else {
            ausgewaehlt.insert(id)
        }
    }

    private func uebernehmen() {
        var sortOrder = abrechnung.positionen.count
        for zeile in erkannt where ausgewaehlt.contains(zeile.id) {
            // Ohne erkannte Kategorie → „sonstige" als Platzhalter; der Editor
            // zeigt die Kategorie prominent und der Nutzer korrigiert sie dort.
            let position = Kostenposition(kategorieID: zeile.kategorieID ?? "sonstige",
                                          bezeichnung: zeile.bezeichnung,
                                          mieteranteil: zeile.betrag,
                                          sortOrder: sortOrder)
            position.abrechnung = abrechnung
            context.insert(position)
            sortOrder += 1
        }
        try? context.save()
        Haptics.success()
        dismiss()
    }
}
