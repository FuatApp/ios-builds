import SwiftUI
import SwiftData
import StudioKit

/// Sheet zum Anlegen/Bearbeiten eines Gewässers (§6.5): Name (Pflicht), „Meine Regeln"
/// (eigene Notizen des Nutzers, §0.1), allgemeine Notizen.
struct AddEditWaterView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    /// nil = neues Gewässer; sonst Edit-Modus.
    private let existingWater: Water?

    @State private var name: String
    @State private var rulesNotes: String
    @State private var notes: String

    init(water: Water? = nil) {
        self.existingWater = water
        _name = State(initialValue: water?.name ?? "")
        _rulesNotes = State(initialValue: water?.rulesNotes ?? "")
        _notes = State(initialValue: water?.notes ?? "")
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("water.field.name", text: $name)
                        .accessibilityIdentifier("water.form.name")
                }
                Section {
                    TextField("water.field.rules", text: $rulesNotes,
                              prompt: Text("water.rules.placeholder"), axis: .vertical)
                        .lineLimit(3...8)
                } header: {
                    Text("water.field.rules")
                } footer: {
                    // §0.1: Deine eigenen Angaben — die App prüft nichts.
                    Text("water.rules.footer")
                }
                Section("water.field.notes") {
                    TextField("water.field.notes", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .navigationTitle(existingWater == nil
                             ? Text("water.add.title") : Text("water.edit.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") { save() }
                        .disabled(!canSave)
                        .accessibilityIdentifier("water.form.save")
                }
            }
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        let trimmedRules = rulesNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        if let water = existingWater {
            water.name = trimmedName
            water.rulesNotes = trimmedRules.isEmpty ? nil : trimmedRules
            water.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
        } else {
            let water = Water(name: trimmedName,
                              rulesNotes: trimmedRules.isEmpty ? nil : trimmedRules,
                              notes: trimmedNotes.isEmpty ? nil : trimmedNotes)
            context.insert(water)
        }
        Haptics.success()
        dismiss()
    }
}
