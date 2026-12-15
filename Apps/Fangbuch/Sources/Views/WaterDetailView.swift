import SwiftUI
import SwiftData
import StudioKit

/// Gewässer-Detail (§6.5): Kopf, Card „Meine Regeln" (falls gefüllt), Notizen,
/// Fänge dieses Gewässers (absteigend). Löschen nur ohne Fänge (§4.2).
struct WaterDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let water: Water

    @State private var showEdit = false
    @State private var showDeleteConfirm = false
    @State private var showBlockedAlert = false
    @State private var showAddRule = false
    @State private var editingRule: SpeciesRule?

    private var sortedRules: [SpeciesRule] {
        water.speciesRules.sorted {
            let lhs = $0.speciesName.lowercased()
            let rhs = $1.speciesName.lowercased()
            if lhs != rhs { return lhs < rhs }
            return $0.createdAt < $1.createdAt
        }
    }

    private var sortedCatches: [Catch] {
        water.catches.sorted {
            if $0.date != $1.date { return $0.date > $1.date }
            return $0.createdAt > $1.createdAt
        }
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Text("water.row.catchCount")
                    Spacer()
                    Text(verbatim: "\(water.catches.count)")
                        .foregroundStyle(.secondary)
                }
            }

            // B3: strukturierte NUTZER-Regeln je Art — beim Fang-Erfassen als Hinweis genutzt.
            Section {
                ForEach(sortedRules) { rule in
                    Button {
                        editingRule = rule
                    } label: {
                        SpeciesRuleRow(rule: rule)
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button("common.delete", systemImage: "trash", role: .destructive) {
                            context.delete(rule)
                        }
                    }
                }
                Button {
                    showAddRule = true
                } label: {
                    Label("rule.add.button", systemImage: "plus.circle")
                }
                .accessibilityIdentifier("water.detail.addRule")
            } header: {
                Text("rule.section.title")
            } footer: {
                // §0.1: Deine eigenen Angaben — die App prüft keine amtlichen Regeln.
                Text("rule.section.footer")
            }

            if let rules = water.rulesNotes, !rules.isEmpty {
                Section {
                    Text(verbatim: rules)
                        .font(.studioBody)
                } header: {
                    Text("water.field.rules")
                } footer: {
                    // §0.1: Fußnote — die App prüft keine Schonzeiten/Mindestmaße.
                    Text("water.rules.footer")
                }
            }

            if let notes = water.notes, !notes.isEmpty {
                Section("water.field.notes") {
                    Text(verbatim: notes)
                        .font(.studioBody)
                }
            }

            if !sortedCatches.isEmpty {
                Section("tab.catches") {
                    ForEach(sortedCatches) { entry in
                        NavigationLink(value: entry) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: rowTitle(entry))
                                    .font(.studioBody)
                                Text(entry.date,
                                     format: .dateTime.day(.twoDigits).month(.twoDigits).year())
                                    .font(.studioCaption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(Text(verbatim: water.name))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showEdit = true
                } label: {
                    Image(systemName: "pencil")
                }
                .accessibilityIdentifier("water.detail.edit")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    if water.catches.isEmpty {
                        showDeleteConfirm = true
                    } else {
                        showBlockedAlert = true
                    }
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityIdentifier("water.detail.delete")
            }
        }
        .sheet(isPresented: $showEdit) {
            AddEditWaterView(water: water)
        }
        .sheet(isPresented: $showAddRule) {
            AddEditSpeciesRuleView(water: water)
        }
        .sheet(item: $editingRule) { rule in
            AddEditSpeciesRuleView(water: water, rule: rule)
        }
        .confirmationDialog("water.delete.confirm", isPresented: $showDeleteConfirm,
                            titleVisibility: .visible) {
            Button("common.delete", role: .destructive) {
                context.delete(water)
                dismiss()
            }
            Button("common.cancel", role: .cancel) {}
        }
        .alert("water.delete.blocked.title", isPresented: $showBlockedAlert) {
            Button("common.ok", role: .cancel) {}
        } message: {
            Text("water.delete.blocked \(water.name) \(water.catches.count)")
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

// MARK: - Regel-Zeile (B3)

private struct SpeciesRuleRow: View {
    let rule: SpeciesRule

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: rule.speciesName)
                .font(.studioBody)
                .accessibilityIdentifier("rule.row")
            if !detailLines.isEmpty {
                Text(verbatim: detailLines.joined(separator: " · "))
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }
            if let note = rule.note, !note.isEmpty {
                Text(verbatim: note)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    private var detailLines: [String] {
        var parts: [String] = []
        let input = rule.ruleInput
        if let from = input.closedFrom, let to = input.closedTo {
            parts.append(String(localized: "rule.row.closed \(from.formatted()) \(to.formatted())"))
        }
        if let minLength = input.minLengthCm {
            parts.append(String(localized: "rule.row.minSize \(CatchFormatters.lengthText(cm: minLength))"))
        }
        return parts
    }
}
