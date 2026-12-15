import SwiftUI
import SwiftData
import StudioKit

/// Ausflug-Detail (B1): Kopf-Daten, Notizen, zugeordnete Fänge (explizit verknüpfte
/// plus Tag/Gewässer-Treffer — gleiche Logik wie die Statistik). Toolbar: Bearbeiten · Löschen.
struct TripDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let trip: Trip

    @Query private var catches: [Catch]

    @State private var showEdit = false
    @State private var showDeleteConfirm = false

    private var calendar: Calendar { .current }

    /// Fänge dieses Ausflugs — Zuordnung wie `TripStatsEngine.belongs` (pure Logik).
    private var tripCatches: [Catch] {
        let tripInput = trip.statsInput
        return catches
            .filter { TripStatsEngine.belongs($0.statsInput, to: tripInput,
                                              calendar: calendar) }
            .sorted {
                if $0.date != $1.date { return $0.date < $1.date }
                return $0.createdAt < $1.createdAt
            }
    }

    private var fishCount: Int {
        tripCatches.reduce(0) { $0 + $1.count }
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Text("catch.field.date")
                    Spacer()
                    Text(trip.date, format: .dateTime.day(.twoDigits).month(.twoDigits)
                        .year().hour().minute())
                        .foregroundStyle(.secondary)
                }
                if let waterName = trip.water?.name {
                    HStack {
                        Text("catch.field.water")
                        Spacer()
                        Text(verbatim: waterName)
                            .foregroundStyle(.secondary)
                    }
                }
                if let duration = TripStatsEngine.durationText(minutes: trip.durationMinutes) {
                    HStack {
                        Text("trip.field.duration")
                        Spacer()
                        Text(verbatim: duration)
                            .foregroundStyle(.secondary)
                    }
                }
                HStack {
                    Text("stats.fish")
                    Spacer()
                    if fishCount == 0 {
                        Text("trip.blankTag")
                            .foregroundStyle(.secondary)
                    } else {
                        Text(verbatim: "\(fishCount)")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let notes = trip.notes, !notes.isEmpty {
                Section("catch.field.notes") {
                    Text(verbatim: notes)
                        .font(.studioBody)
                }
            }

            if !tripCatches.isEmpty {
                Section("tab.catches") {
                    ForEach(tripCatches) { entry in
                        NavigationLink(value: entry) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: rowTitle(entry))
                                    .font(.studioBody)
                                Text(entry.date, format: .dateTime.hour().minute())
                                    .font(.studioCaption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(Text(trip.date, format: .dateTime.day(.twoDigits)
            .month(.twoDigits).year()))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showEdit = true
                } label: {
                    Image(systemName: "pencil")
                }
                .accessibilityIdentifier("trip.detail.edit")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityIdentifier("trip.detail.delete")
            }
        }
        .sheet(isPresented: $showEdit) {
            AddEditTripView(trip: trip)
        }
        .confirmationDialog("trip.delete.confirm", isPresented: $showDeleteConfirm,
                            titleVisibility: .visible) {
            Button("common.delete", role: .destructive) {
                context.delete(trip)
                dismiss()
            }
            Button("common.cancel", role: .cancel) {}
        }
    }

    private func rowTitle(_ entry: Catch) -> String {
        var title = entry.count > 1 ? "\(entry.speciesName) ×\(entry.count)" : entry.speciesName
        if let measurements = CatchFormatters.measurementsShort(
            lengthCm: entry.lengthCm, weightGrams: entry.weightGrams) {
            title += " · " + measurements
        }
        return title
    }
}
