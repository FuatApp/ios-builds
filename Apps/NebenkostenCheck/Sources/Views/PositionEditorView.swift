import SwiftUI
import SwiftData
import StudioKit

/// Positions-Editor: Kategorie aus dem BetrKV-Katalog wählen, Bezeichnung + Beträge
/// erfassen. Zeigt direkt die Laien-Erklärung der gewählten Kategorie (Kern-Loop 2:
/// „Verstehen" passiert schon beim Erfassen).
struct PositionEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let abrechnung: Abrechnung
    /// `nil` = neue Position.
    let position: Kostenposition?

    @State private var kategorieID: String?
    @State private var bezeichnung = ""
    @State private var mieteranteilText = ""
    @State private var gesamtkostenText = ""
    @State private var lohnanteilText = ""
    @State private var umlageschluessel: Umlageschluessel = .unbekannt
    @State private var showKatalogPicker = false

    init(abrechnung: Abrechnung, position: Kostenposition?) {
        self.abrechnung = abrechnung
        self.position = position
        if let position {
            _kategorieID = State(initialValue: position.kategorieID)
            _bezeichnung = State(initialValue: position.bezeichnung)
            _mieteranteilText = State(initialValue: Format.zahl(position.mieteranteil))
            if let gesamt = position.gesamtkosten {
                _gesamtkostenText = State(initialValue: Format.zahl(gesamt))
            }
            if let lohn = position.lohnanteil {
                _lohnanteilText = State(initialValue: Format.zahl(lohn))
            }
            _umlageschluessel = State(initialValue: position.umlageschluessel)
        }
    }

    private var kategorie: BetrKVKategorie? {
        kategorieID.flatMap { BetrKVKatalog.kategorie(id: $0) }
    }

    private var mieteranteil: Decimal? {
        guard let wert = BetragParser.parse(mieteranteilText), wert > 0 else { return nil }
        return wert
    }

    private var formOK: Bool {
        kategorie != nil && mieteranteil != nil
            && !bezeichnung.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        Form {
            Section("position.section.kategorie") {
                Button {
                    showKatalogPicker = true
                } label: {
                    HStack {
                        if let kategorie {
                            Label(LocalizedStringKey(kategorie.titelKey),
                                  systemImage: kategorie.symbol)
                        } else {
                            Text("position.kategorie.waehlen")
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .foregroundStyle(.primary)
                .accessibilityIdentifier("position.kategorie")

                if let kategorie {
                    // Laien-Erklärung + Falle direkt im Editor (REVIEW-PENDING-Content).
                    VStack(alignment: .leading, spacing: StudioSpacing.xs) {
                        Text(LocalizedStringKey(kategorie.erklaerungKey))
                            .font(.studioCaption)
                            .foregroundStyle(.secondary)
                        UmlagestatusBadge(status: kategorie.umlagestatus)
                    }
                }
            }

            Section("position.section.betraege") {
                TextField("position.bezeichnung.placeholder", text: $bezeichnung)
                    .accessibilityIdentifier("position.bezeichnung")
                TextField("position.mieteranteil.placeholder", text: $mieteranteilText)
                    .keyboardType(.decimalPad)
                    .accessibilityIdentifier("position.mieteranteil")
                TextField("position.gesamtkosten.placeholder", text: $gesamtkostenText)
                    .keyboardType(.decimalPad)
            }

            Section {
                Picker("position.schluessel", selection: $umlageschluessel) {
                    ForEach(Umlageschluessel.allCases, id: \.self) { schluessel in
                        Text(LocalizedStringKey(schluessel.titelKey)).tag(schluessel)
                    }
                }
            } footer: {
                Text("position.schluessel.hinweis")
            }

            if kategorie?.para35a == .handwerkerNurMitLohnanteil {
                Section {
                    TextField("position.lohnanteil.placeholder", text: $lohnanteilText)
                        .keyboardType(.decimalPad)
                } header: {
                    Text("position.section.lohnanteil")
                } footer: {
                    // BMF Rz. 40: nur ausgewiesene Beträge — nie schätzen.
                    Text("position.lohnanteil.hinweis")
                }
            }
        }
        .navigationTitle(position == nil ? "position.title.neu" : "position.title.bearbeiten")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("common.save") { save() }
                    .disabled(!formOK)
                    .accessibilityIdentifier("position.save")
            }
        }
        .sheet(isPresented: $showKatalogPicker) {
            NavigationStack {
                KatalogPickerView(auswahl: $kategorieID) { gewaehlte in
                    // Bezeichnung vorbelegen, wenn noch leer.
                    if bezeichnung.trimmingCharacters(in: .whitespaces).isEmpty {
                        bezeichnung = gewaehlte.titel
                    }
                }
            }
        }
    }

    private func save() {
        guard let kategorieID, let mieteranteil else { return }
        let gesamt = BetragParser.parse(gesamtkostenText)
        let lohn = BetragParser.parse(lohnanteilText)
        let name = bezeichnung.trimmingCharacters(in: .whitespaces)

        if let position {
            position.kategorieID = kategorieID
            position.bezeichnung = name
            position.mieteranteil = mieteranteil
            position.gesamtkosten = gesamt
            position.umlageschluesselRaw = umlageschluessel.rawValue
            position.lohnanteil = lohn
        } else {
            let neu = Kostenposition(kategorieID: kategorieID,
                                     bezeichnung: name,
                                     mieteranteil: mieteranteil,
                                     gesamtkosten: gesamt,
                                     umlageschluessel: umlageschluessel,
                                     lohnanteil: lohn,
                                     sortOrder: abrechnung.positionen.count)
            neu.abrechnung = abrechnung
            context.insert(neu)
        }
        try? context.save()
        Haptics.success()
        dismiss()
    }
}

// MARK: - Katalog-Picker

/// Durchsuchbarer Picker über alle Katalog-Kategorien (umlagefähig + Klassiker).
struct KatalogPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var auswahl: String?
    var onSelect: (BetrKVKategorie) -> Void = { _ in }

    @State private var suchtext = ""

    private func gefiltert(_ kategorien: [BetrKVKategorie]) -> [BetrKVKategorie] {
        let query = suchtext.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return kategorien }
        return kategorien.filter { $0.titel.lowercased().contains(query) }
    }

    var body: some View {
        List {
            Section("katalog.section.umlagefaehig") {
                ForEach(gefiltert(BetrKVKatalog.umlagefaehige)) { kategorie in
                    row(kategorie)
                }
            }
            Section("katalog.section.nichtUmlagefaehig") {
                ForEach(gefiltert(BetrKVKatalog.nichtUmlagefaehige)) { kategorie in
                    row(kategorie)
                }
            }
        }
        .searchable(text: $suchtext, prompt: Text("katalog.suche"))
        .navigationTitle("position.kategorie.waehlen")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.cancel") { dismiss() }
            }
        }
    }

    private func row(_ kategorie: BetrKVKategorie) -> some View {
        Button {
            auswahl = kategorie.id
            onSelect(kategorie)
            dismiss()
        } label: {
            HStack {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(LocalizedStringKey(kategorie.titelKey))
                        Text(kategorie.rechtsgrundlage)
                            .font(.studioCaption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: kategorie.symbol)
                }
                Spacer()
                if auswahl == kategorie.id {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                }
            }
        }
        .foregroundStyle(.primary)
        .accessibilityIdentifier("katalog.pick.\(kategorie.id)")
    }
}

// MARK: - Status-Badge

/// Kleines Badge für den Umlage-Status — neutral formuliert (RDG).
struct UmlagestatusBadge: View {
    let status: Umlagestatus

    private var textKey: String {
        switch status {
        case .umlagefaehig: return "badge.umlagefaehig"
        case .nurWennVereinbart: return "badge.nurWennVereinbart"
        case .nichtUmlagefaehig: return "badge.nichtUmlagefaehig"
        case .haeufigStrittig: return "badge.strittig"
        }
    }

    private var farbe: Color {
        switch status {
        case .umlagefaehig: return .green
        case .nurWennVereinbart: return .orange
        case .nichtUmlagefaehig: return .red
        case .haeufigStrittig: return .orange
        }
    }

    var body: some View {
        Text(LocalizedStringKey(textKey))
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, StudioSpacing.sm)
            .padding(.vertical, 3)
            .background(farbe.opacity(0.15))
            .foregroundStyle(farbe)
            .clipShape(Capsule())
    }
}
