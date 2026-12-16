import SwiftUI
import SwiftData
import StudioKit

/// Add-/Edit-Sheet für Einnahmen (§7). Betragsfeld zuerst und autofokussiert.
struct QuickAddSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(TaxSettings.self) private var settings
    @Environment(SubscriptionManager.self) private var subs
    @Query private var allEntries: [IncomeEntry]

    /// nil = neue Einnahme, sonst Edit-Modus.
    private let entry: IncomeEntry?

    @State private var amountText: String
    @State private var date: Date
    @State private var vatSelection: Int?
    @State private var client: String
    @State private var note: String
    @State private var showPaywall = false
    @FocusState private var amountFocused: Bool

    init(entry: IncomeEntry? = nil) {
        self.entry = entry
        _amountText = State(initialValue: entry.map { Self.editText(cents: $0.amountCents) } ?? "")
        _date = State(initialValue: entry?.date ?? .now)
        _client = State(initialValue: entry?.client ?? "")
        _note = State(initialValue: entry?.note ?? "")
    }

    private var titleKey: LocalizedStringKey {
        entry == nil ? "income.add.title" : "income.edit.title"
    }

    private var showVat: Bool {
        settings.mode == .germanTariff && !settings.isKleinunternehmer
    }

    /// Gewählter USt-Satz: explizite Auswahl > bestehender Wert > Default aus den Einstellungen.
    private var selectedVatRate: Int {
        vatSelection ?? entry?.vatRateRaw ?? settings.defaultVatRate
    }

    private var parsedCents: Int? {
        TaxEstimator.parseAmountCents(amountText)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("income.field.amount")
                        Spacer()
                        TextField(text: $amountText,
                                  prompt: Text(verbatim: Self.zeroPlaceholder)) {
                            Text("income.field.amount")
                        }
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .focused($amountFocused)
                        .accessibilityIdentifier("quickadd.amount")
                    }
                    DatePicker("income.field.date", selection: $date, displayedComponents: .date)
                    if showVat {
                        VStack(alignment: .leading, spacing: StudioSpacing.xs) {
                            Text("income.field.vat")
                            Picker("income.field.vat", selection: vatBinding) {
                                Text(verbatim: "19 %").tag(19)
                                Text(verbatim: "7 %").tag(7)
                                Text(verbatim: "0 %").tag(0)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }
                    }
                }
                Section {
                    TextField("income.field.client", text: $client)
                    TextField("income.field.note", text: $note)
                }
            }
            .navigationTitle(Text(titleKey))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") { save() }
                        .disabled(parsedCents == nil)
                        .accessibilityIdentifier("quickadd.save")
                }
            }
            .onAppear { amountFocused = true }
            // §15.2: Eingaben über dem Limit ignorieren (letzten gültigen Stand behalten).
            .onChange(of: amountText) { old, new in
                if new.count > old.count,
                   TaxEstimator.parseAmountCents(new) == nil,
                   TaxEstimator.parseAmountCents(old) != nil {
                    amountText = old
                }
            }
            .onChange(of: client) { _, new in
                if new.count > 80 { client = String(new.prefix(80)) }
            }
            .onChange(of: note) { _, new in
                if new.count > 200 { note = String(new.prefix(200)) }
            }
            .paywall(isPresented: $showPaywall)
        }
        .presentationDetents([.medium, .large])
    }

    private var vatBinding: Binding<Int> {
        Binding(get: { selectedVatRate }, set: { vatSelection = $0 })
    }

    private func save() {
        guard let cents = parsedCents else { return }
        let vatRate = showVat ? selectedVatRate : 0
        let trimmedClient = client.trimmingCharacters(in: .whitespaces)
        let trimmedNote = note.trimmingCharacters(in: .whitespaces)

        if let entry {
            // Bearbeiten ist immer erlaubt (§7 Free-Limit gilt nur für NEUE Einnahmen).
            entry.amountCents = cents
            entry.date = date
            entry.client = trimmedClient.isEmpty ? nil : trimmedClient
            entry.note = trimmedNote.isEmpty ? nil : trimmedNote
            entry.vatRateRaw = vatRate
        } else {
            // Free-Limit: zählt gegen den Kalendermonat des GEWÄHLTEN Datums (§15.8).
            let count = TaxEstimator.entryCount(inMonthOf: date, dates: allEntries.map(\.date))
            if count >= 10, !subs.isPro {
                showPaywall = true
                return
            }
            let new = IncomeEntry(amountCents: cents,
                                  date: date,
                                  client: trimmedClient.isEmpty ? nil : trimmedClient,
                                  note: trimmedNote.isEmpty ? nil : trimmedNote,
                                  vatRateRaw: vatRate)
            context.insert(new)
        }
        Haptics.success()
        WidgetBridge.refresh(context, settings: settings.snapshot)
        dismiss()
    }

    // MARK: - Formatierung

    /// Lokalisierter Platzhalter „0,00" / "0.00".
    private static var zeroPlaceholder: String {
        Decimal.zero.formatted(.number.precision(.fractionLength(2)))
    }

    /// Bestehenden Cent-Betrag als editierbaren Text (ohne Tausendertrennzeichen).
    private static func editText(cents: Int) -> String {
        (Decimal(cents) / 100).formatted(.number.precision(.fractionLength(2)).grouping(.never))
    }
}
