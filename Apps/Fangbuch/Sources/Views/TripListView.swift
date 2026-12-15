import SwiftUI
import SwiftData
import StudioKit

/// Tab 2 — Ausflüge (B1), nach Monat gruppiert. Trips sind Free und unbegrenzt;
/// ein Ausflug ohne Fisch ist ein „Schneidertag" — 1 Tap über den Blitz-Button.
struct TripListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\Trip.date, order: .reverse),
                  SortDescriptor(\Trip.createdAt, order: .reverse)])
    private var trips: [Trip]
    @Query private var catches: [Catch]
    @Query(sort: [SortDescriptor(\Water.name)]) private var waters: [Water]

    /// Zuletzt gewähltes Gewässer — geteilt mit dem Fang-Formular (§6.3.3).
    @AppStorage("fangbuch.lastWaterID") private var lastWaterID = ""

    @State private var showAdd = false
    @State private var pendingDelete: Trip?

    private var calendar: Calendar { .current }
    private var catchInputs: [CatchInput] { catches.map(\.statsInput) }

    private struct MonthGroup: Identifiable {
        let id: Date
        let trips: [Trip]
    }

    private var groups: [MonthGroup] {
        let grouped = Dictionary(grouping: trips) { trip in
            calendar.dateInterval(of: .month, for: trip.date)?.start
                ?? calendar.startOfDay(for: trip.date)
        }
        return grouped.keys.sorted(by: >).map { MonthGroup(id: $0, trips: grouped[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if trips.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .navigationTitle("tab.trips")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        quickBlankTrip()
                    } label: {
                        Label("trip.quickBlank", systemImage: "moon.zzz")
                    }
                    .accessibilityIdentifier("trip.list.quickBlank")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityIdentifier("trip.list.add")
                }
            }
            .sheet(isPresented: $showAdd) { AddEditTripView() }
            .confirmationDialog("trip.delete.confirm", isPresented: deleteDialogBinding,
                                titleVisibility: .visible) {
                Button("common.delete", role: .destructive) {
                    if let trip = pendingDelete {
                        withAnimation { context.delete(trip) }
                    }
                    pendingDelete = nil
                }
                Button("common.cancel", role: .cancel) { pendingDelete = nil }
            }
            .navigationDestination(for: Trip.self) { trip in
                TripDetailView(trip: trip)
            }
            .navigationDestination(for: Catch.self) { entry in
                CatchDetailView(entry: entry)
            }
        }
    }

    private var deleteDialogBinding: Binding<Bool> {
        Binding(get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } })
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("trip.empty.title", systemImage: "figure.fishing")
        } description: {
            Text("trip.empty.subtitle")
        } actions: {
            Button("trip.empty.cta") { showAdd = true }
                .buttonStyle(.studio)
                .frame(maxWidth: 260)
                .accessibilityIdentifier("trip.empty.cta")
        }
    }

    private var list: some View {
        List {
            ForEach(groups) { group in
                Section {
                    ForEach(group.trips) { trip in
                        NavigationLink(value: trip) {
                            TripRow(trip: trip,
                                    fishCount: TripStatsEngine.fishCount(
                                        for: trip.statsInput, catches: catchInputs,
                                        calendar: calendar))
                        }
                        .swipeActions {
                            Button("common.delete", systemImage: "trash", role: .destructive) {
                                pendingDelete = trip
                            }
                        }
                    }
                } header: {
                    Text(group.id, format: .dateTime.month(.wide).year())
                }
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: trips.count)
    }

    // MARK: - Schneidertag mit 1 Tap (B1)

    /// Legt sofort einen Ausflug „jetzt" am zuletzt genutzten Gewässer an.
    /// Ohne ein einziges Gewässer öffnet stattdessen das volle Formular.
    private func quickBlankTrip() {
        let water = waters.first { $0.id == UUID(uuidString: lastWaterID) } ?? waters.first
        guard let water else {
            showAdd = true
            return
        }
        let trip = Trip(date: .now, water: water)
        withAnimation { context.insert(trip) }
        lastWaterID = water.id.uuidString
        Haptics.success()
    }
}

// MARK: - Zeile (B1)

private struct TripRow: View {
    let trip: Trip
    let fishCount: Int

    var body: some View {
        HStack(spacing: StudioSpacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                // Test-Lektion: Identifier auf dem Text, NIE auf dem Zellen-Container.
                Text(trip.date, format: .dateTime.day(.twoDigits).month(.twoDigits).year())
                    .font(.studioHeadline)
                    .accessibilityIdentifier("trip.row")
                if let waterName = trip.water?.name {
                    Text(verbatim: waterName)
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let duration = TripStatsEngine.durationText(minutes: trip.durationMinutes) {
                    Text(verbatim: duration)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if fishCount == 0 {
                Text("trip.blankTag")
                    .font(.studioCaption)
                    .padding(.horizontal, StudioSpacing.sm)
                    .padding(.vertical, 3)
                    .background(Color.studioSecondaryBackground, in: Capsule())
                    .foregroundStyle(.secondary)
            } else {
                Text("trip.row.fish \(fishCount)")
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
