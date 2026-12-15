import SwiftUI
import SwiftData
import StudioKit

/// Sheet zum Anlegen/Bearbeiten einer strukturierten NUTZER-Regel (B3):
/// Art (Pflicht, Freitext + Chips), Mindestmaß (optional), jährliche Schonzeit
/// von–bis (optional, Monat/Tag ohne Jahr), Notiz. Alles kommt vom Nutzer selbst.
struct AddEditSpeciesRuleView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    /// Gewässer, zu dem die Regel gehört (bereits persistiert).
    let water: Water
    /// nil = neue Regel; sonst Edit-Modus.
    private let existingRule: SpeciesRule?

    @State private var speciesName: String
    @State private var minLengthText: String
    @State private var hasClosedSeason: Bool
    @State private var fromMonth: Int
    @State private var fromDay: Int
    @State private var toMonth: Int
    @State private var toDay: Int
    @State private var note: String

    init(water: Water, rule: SpeciesRule? = nil) {
        self.water = water
        self.existingRule = rule
        _speciesName = State(initialValue: rule?.speciesName ?? "")
        if let minLength = rule?.minLengthCm {
            _minLengthText = State(initialValue: minLength
                .formatted(.number.precision(.fractionLength(0...1)).grouping(.never)))
        } else {
            _minLengthText = State(initialValue: "")
        }
        let hasSeason = rule?.closedFromMonth != nil && rule?.closedToMonth != nil
        _hasClosedSeason = State(initialValue: hasSeason)
        _fromMonth = State(initialValue: rule?.closedFromMonth ?? 2)
        _fromDay = State(initialValue: rule?.closedFromDay ?? 1)
        _toMonth = State(initialValue: rule?.closedToMonth ?? 4)
        _toDay = State(initialValue: rule?.closedToDay ?? 30)
        _note = State(initialValue: rule?.note ?? "")
    }

    private var canSave: Bool {
        !speciesName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var monthSymbols: [String] {
        Calendar.current.standaloneMonthSymbols
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("catch.field.species") {
                    TextField("catch.field.species", text: $speciesName)
                        .accessibilityIdentifier("rule.form.species")
                        .onChange(of: speciesName) { _, new in
                            if new.count > 60 { speciesName = String(new.prefix(60)) }
                        }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: StudioSpacing.sm) {
                            ForEach(SpeciesSuggestion.all) { suggestion in
                                Button {
                                    speciesName = suggestion.localizedName
                                    Haptics.selection()
                                } label: {
                                    Text(verbatim: suggestion.localizedName)
                                        .font(.studioCaption)
                                        .padding(.horizontal, StudioSpacing.sm + 2)
                                        .padding(.vertical, 5)
                                        .background(Color.studioSecondaryBackground,
                                                    in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section {
                    HStack {
                        Text("rule.field.minLength")
                        Spacer()
                        TextField(text: $minLengthText, prompt: Text(verbatim: "45")) {
                            Text("rule.field.minLength")
                        }
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 100)
                        .accessibilityIdentifier("rule.form.minLength")
                    }
                }

                Section {
                    Toggle("rule.field.closedSeason", isOn: $hasClosedSeason.animation())
                        .accessibilityIdentifier("rule.form.closedToggle")
                    if hasClosedSeason {
                        monthDayPicker(labelKey: "rule.field.closedFrom",
                                       month: $fromMonth, day: $fromDay)
                        monthDayPicker(labelKey: "rule.field.closedTo",
                                       month: $toMonth, day: $toDay)
                    }
                } footer: {
                    Text("rule.closedSeason.footer")
                }

                Section("catch.field.notes") {
                    TextField("catch.field.notes", text: $note, axis: .vertical)
                        .lineLimit(2...4)
                        .onChange(of: note) { _, new in
                            if new.count > 120 { note = String(new.prefix(120)) }
                        }
                }
            }
            .navigationTitle(existingRule == nil
                             ? Text("rule.add.title") : Text("rule.edit.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") { save() }
                        .disabled(!canSave)
                        .accessibilityIdentifier("rule.form.save")
                }
            }
        }
    }

    /// Tag + Monat als zwei kompakte Menü-Picker in einer Zeile (jährlich, ohne Jahr).
    private func monthDayPicker(labelKey: LocalizedStringKey,
                                month: Binding<Int>, day: Binding<Int>) -> some View {
        HStack {
            Text(labelKey)
            Spacer()
            Picker(labelKey, selection: day) {
                ForEach(1...31, id: \.self) { value in
                    Text(verbatim: "\(value)").tag(value)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            Picker(labelKey, selection: month) {
                ForEach(1...12, id: \.self) { value in
                    Text(verbatim: monthSymbols[value - 1]).tag(value)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
        }
    }

    private func save() {
        let trimmedSpecies = speciesName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSpecies.isEmpty else { return }
        let minLength = CatchFormatters.parseLengthCm(minLengthText)
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        if let rule = existingRule {
            rule.speciesName = trimmedSpecies
            rule.minLengthCm = minLength
            rule.closedFromMonth = hasClosedSeason ? fromMonth : nil
            rule.closedFromDay = hasClosedSeason ? fromDay : nil
            rule.closedToMonth = hasClosedSeason ? toMonth : nil
            rule.closedToDay = hasClosedSeason ? toDay : nil
            rule.note = trimmedNote.isEmpty ? nil : trimmedNote
        } else {
            let rule = SpeciesRule(speciesName: trimmedSpecies,
                                   minLengthCm: minLength,
                                   closedFromMonth: hasClosedSeason ? fromMonth : nil,
                                   closedFromDay: hasClosedSeason ? fromDay : nil,
                                   closedToMonth: hasClosedSeason ? toMonth : nil,
                                   closedToDay: hasClosedSeason ? toDay : nil,
                                   note: trimmedNote.isEmpty ? nil : trimmedNote,
                                   water: water)
            context.insert(rule)
        }
        Haptics.success()
        dismiss()
    }
}
