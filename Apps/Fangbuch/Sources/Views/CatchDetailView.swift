import SwiftUI
import SwiftData
import UIKit
import StudioKit

/// Detailansicht eines Fangs (§6.4): Foto groß (falls vorhanden), alle Felder als
/// StudioCard-Zeilen. Toolbar: Bearbeiten · Löschen (mit Confirmation).
struct CatchDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let entry: Catch

    @Query private var allCatches: [Catch]

    @State private var showEdit = false
    @State private var showDeleteConfirm = false
    @State private var showShareCard = false

    /// B2: hält dieser Fang aktuell einen Arten-Rekord (Länge oder Gewicht)?
    private var isRecord: Bool {
        PersonalBests.recordIDs(catches: allCatches.map(\.statsInput)).contains(entry.id)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: StudioSpacing.md) {
                // Kein Platzhalter-Block ohne Foto (§6.4).
                if let data = entry.photoData, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md,
                                                    style: .continuous))
                }

                // B2: Trophäen-Banner, wenn dieser Fang den Arten-Rekord hält.
                if isRecord {
                    StudioCard {
                        Label {
                            Text("catch.pb.detail \(entry.speciesName)")
                                .font(.studioBody)
                        } icon: {
                            Image(systemName: "trophy.fill")
                                .foregroundStyle(.yellow)
                        }
                        .accessibilityIdentifier("catch.detail.pb")
                    }
                }

                // 1.1 Share-Cards: prominenter Teilen-Button — FREE, unser Wachstumskanal.
                Button {
                    showShareCard = true
                } label: {
                    Label("share.card.button", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.studio)
                .accessibilityIdentifier("catch.detail.shareCard")

                StudioCard {
                    VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                        detailRow(label: "catch.field.species", value: speciesText)
                        Divider()
                        detailRow(label: "catch.field.water", value: entry.water?.name ?? "–")
                        Divider()
                        detailRow(label: "catch.field.date",
                                  value: entry.date.formatted(date: .abbreviated,
                                                              time: .shortened))
                        if let length = entry.lengthCm {
                            Divider()
                            detailRow(label: "catch.field.length",
                                      value: CatchFormatters.lengthText(cm: length))
                        }
                        if let grams = entry.weightGrams {
                            Divider()
                            detailRow(label: "catch.field.weight",
                                      value: CatchFormatters.weightText(grams: grams))
                        }
                        if let bait = entry.bait, !bait.isEmpty {
                            Divider()
                            detailRow(label: "catch.field.bait", value: bait)
                        }
                        if entry.weather != nil || entry.airTempCelsius != nil {
                            Divider()
                            weatherRow
                        }
                        // B4: Mondphase — offline aus dem Fangdatum berechnet.
                        Divider()
                        moonRow
                        if let trip = entry.trip {
                            Divider()
                            detailRow(label: "tab.trips",
                                      value: trip.date.formatted(date: .abbreviated,
                                                                 time: .omitted))
                        }
                    }
                }

                if let notes = entry.notes, !notes.isEmpty {
                    StudioCard {
                        VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                            Text("catch.field.notes")
                                .font(.studioCaption)
                                .foregroundStyle(.secondary)
                            Text(verbatim: notes)
                                .font(.studioBody)
                        }
                    }
                }
            }
            .padding(StudioSpacing.md)
        }
        .navigationTitle(Text(verbatim: entry.speciesName))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showEdit = true
                } label: {
                    Image(systemName: "pencil")
                }
                .accessibilityIdentifier("catch.detail.edit")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityIdentifier("catch.detail.delete")
            }
        }
        .sheet(isPresented: $showEdit) {
            AddEditCatchView(entry: entry)
        }
        .sheet(isPresented: $showShareCard) {
            ShareCardPreviewSheet { design in
                CatchShareCardView(design: design,
                                   speciesText: speciesText,
                                   measurements: CatchFormatters.measurementsShort(
                                       lengthCm: entry.lengthCm,
                                       weightGrams: entry.weightGrams),
                                   waterName: entry.water?.name,
                                   date: entry.date,
                                   photo: entry.photoData.flatMap(UIImage.init(data:)))
            }
        }
        .confirmationDialog("catch.delete.confirm", isPresented: $showDeleteConfirm,
                            titleVisibility: .visible) {
            Button("common.delete", role: .destructive) {
                context.delete(entry)
                dismiss()
            }
            Button("common.cancel", role: .cancel) {}
        }
    }

    private var speciesText: String {
        entry.count > 1 ? "\(entry.speciesName) ×\(entry.count)" : entry.speciesName
    }

    private func detailRow(label: LocalizedStringKey, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.studioCaption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(verbatim: value)
                .font(.studioBody)
                .multilineTextAlignment(.trailing)
        }
    }

    private var moonRow: some View {
        let phase = MoonPhase.phase(for: entry.date)
        // Konvention: Key erst materialisieren, dann LocalizedStringKey.
        let phaseKey = phase.localizedKey
        return HStack(alignment: .firstTextBaseline) {
            Text("catch.field.moon")
                .font(.studioCaption)
                .foregroundStyle(.secondary)
            Spacer()
            Image(systemName: phase.systemImage)
            Text(LocalizedStringKey(phaseKey))
                .font(.studioBody)
        }
    }

    private var weatherRow: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("catch.field.weather")
                .font(.studioCaption)
                .foregroundStyle(.secondary)
            Spacer()
            if let weather = entry.weather {
                Image(systemName: weather.systemImage)
                // Konvention: Key erst materialisieren, dann LocalizedStringKey.
                Text(LocalizedStringKey(weather.localizedKey))
                    .font(.studioBody)
            }
            if let temp = entry.airTempCelsius {
                Text(verbatim: "\(temp) °C")
                    .font(.studioBody)
            }
        }
    }
}
