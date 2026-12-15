import SwiftUI
import SwiftData
import StudioKit

/// Sheet zum Erfassen/Bearbeiten eines Ausflugs (B1): Gewässer (Pflicht), Datum ≤ jetzt,
/// optionale Dauer (30-min-Schritte), Notizen. Ein Ausflug ohne Fänge ist automatisch
/// ein „Schneidertag" — es gibt bewusst kein extra Flag.
struct AddEditTripView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Query(sort: [SortDescriptor(\Water.name)]) private var waters: [Water]

    /// Zuletzt gewähltes Gewässer — geteilt mit dem Fang-Formular (§6.3.3).
    @AppStorage("fangbuch.lastWaterID") private var lastWaterID = ""

    /// nil = neuer Ausflug; sonst Edit-Modus.
    private let existingTrip: Trip?

    @State private var selectedWaterID: UUID?
    @State private var date: Date
    @State private var durationMinutes: Int?
    @State private var notes: String
    @State private var showNewWaterAlert = false
    @State private var newWaterName = ""

    init(trip: Trip? = nil) {
        self.existingTrip = trip
        _selectedWaterID = State(initialValue: trip?.water?.id)
        _date = State(initialValue: trip?.date ?? .now)
        _durationMinutes = State(initialValue: trip?.durationMinutes)
        _notes = State(initialValue: trip?.notes ?? "")
    }

    private var selectedWater: Water? {
        waters.first { $0.id == selectedWaterID }
    }

    private var canSave: Bool {
        selectedWater != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("catch.field.water", selection: $selectedWaterID) {
                        ForEach(waters) { water in
                            Text(verbatim: water.name).tag(Optional(water.id))
                        }
                    }
                    .accessibilityIdentifier("trip.form.water")
                    Button("catch.field.newWater") {
                        showNewWaterAlert = true
                    }
                    .accessibilityIdentifier("trip.form.newWater")
                }
                Section {
                    // Ausflug in der Zukunft durch Picker-Range unmöglich (§14).
                    DatePicker("catch.field.date", selection: $date, in: ...Date.now)
                }
                Section {
                    Stepper {
                        HStack {
                            Text("trip.field.duration")
                            Spacer()
                            Text(verbatim: durationText)
                                .foregroundStyle(.secondary)
                            if durationMinutes != nil {
                                Button {
                                    durationMinutes = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } onIncrement: {
                        durationMinutes = min(1_440, (durationMinutes ?? 0) + 30)
                    } onDecrement: {
                        let next = (durationMinutes ?? 0) - 30
                        durationMinutes = next <= 0 ? nil : next
                    }
                } footer: {
                    Text("trip.field.duration.footer")
                }
                Section("catch.field.notes") {
                    TextField("catch.field.notes", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                        .onChange(of: notes) { _, new in
                            if new.count > 300 { notes = String(new.prefix(300)) }
                        }
                }
            }
            .navigationTitle(existingTrip == nil
                             ? Text("trip.add.title") : Text("trip.edit.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                        .accessibilityIdentifier("trip.form.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") { save() }
                        .disabled(!canSave)
                        .accessibilityIdentifier("trip.form.save")
                }
            }
            .alert("catch.field.newWater", isPresented: $showNewWaterAlert) {
                TextField("water.field.name", text: $newWaterName)
                Button("common.cancel", role: .cancel) { newWaterName = "" }
                Button("common.save") { createInlineWater() }
            }
            .onAppear {
                guard existingTrip == nil, selectedWaterID == nil else { return }
                if let uuid = UUID(uuidString: lastWaterID),
                   waters.contains(where: { $0.id == uuid }) {
                    selectedWaterID = uuid
                } else if let first = waters.first, waters.count == 1 {
                    selectedWaterID = first.id
                } else if waters.isEmpty {
                    // 0 Gewässer: direkt der Inline-Flow — nie ein leerer Pflicht-Picker (§14).
                    showNewWaterAlert = true
                }
            }
        }
    }

    private var durationText: String {
        TripStatsEngine.durationText(minutes: durationMinutes) ?? "–"
    }

    private func createInlineWater() {
        let trimmed = newWaterName.trimmingCharacters(in: .whitespacesAndNewlines)
        newWaterName = ""
        guard !trimmed.isEmpty else { return }
        let water = Water(name: trimmed)
        context.insert(water)
        selectedWaterID = water.id
    }

    private func save() {
        guard let water = selectedWater else { return }
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        if let trip = existingTrip {
            trip.date = date
            trip.durationMinutes = durationMinutes
            trip.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
            trip.water = water
        } else {
            let trip = Trip(date: date,
                            durationMinutes: durationMinutes,
                            notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
                            water: water)
            context.insert(trip)
        }
        lastWaterID = water.id.uuidString
        Haptics.success()
        dismiss()
    }
}
