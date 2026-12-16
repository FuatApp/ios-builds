import SwiftUI
import SwiftData
import StudioKit

/// App-spezifische Sektion in der StudioKit-`SettingsView`:
/// Datenquellen-Hinweis (Referenzjahr!), Alle Daten löschen, RDG-Disclaimer-Fußzeile.
struct NebenkostenCheckSettingsSection: View {
    @Environment(\.modelContext) private var context

    @State private var confirmDelete = false

    var body: some View {
        Section {
            quellenRow
            deleteRow
        } header: {
            Text("settings.nkcheck.section")
        } footer: {
            // RDG-Disclaimer (Standard-Stelle 2 von 3: Onboarding, Einstellungen, PDF).
            Text("rdg.disclaimer")
        }
    }

    /// Transparenz: Referenzjahr + Quellen der Vergleichswerte — Pflicht laut
    /// CONTENT.md 2.1 („referenceYear im UI anzeigen").
    private var quellenRow: some View {
        VStack(alignment: .leading, spacing: StudioSpacing.xs) {
            Label("settings.quellen.titel", systemImage: "chart.bar.doc.horizontal")
            Text("katalog.quelle.dmb")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Alle Daten löschen (Vertrauens-Feature)

    private var deleteRow: some View {
        Button(role: .destructive) {
            confirmDelete = true
        } label: {
            Label("settings.deleteAll", systemImage: "trash")
        }
        .accessibilityIdentifier("settings.deleteAll")
        .confirmationDialog("settings.deleteAll.confirm.title",
                            isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("settings.deleteAll.confirm.action", role: .destructive) {
                deleteAllData()
            }
            Button("common.cancel", role: .cancel) {}
        } message: {
            Text("settings.deleteAll.confirm.message")
        }
    }

    private func deleteAllData() {
        try? context.delete(model: Kostenposition.self)
        try? context.delete(model: Abrechnung.self)
        try? context.save()
        Haptics.success()
    }
}
