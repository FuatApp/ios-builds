import SwiftUI
import SwiftData
import StudioKit

/// Anlage/Bearbeitung einer Abrechnung: Stammdaten (Titel, Zeitraum, Zugang,
/// Wohnfläche, Vorauszahlungen). Positionen werden danach in der Detail-Ansicht
/// erfasst (manuell oder per Scan/PDF-Vorbefüllung).
struct AbrechnungFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    /// `nil` = neue Abrechnung anlegen.
    var abrechnung: Abrechnung?

    @State private var titel = ""
    @State private var zeitraumBeginn: Date
    @State private var zeitraumEnde: Date
    @State private var zugangsdatum = Date.now
    @State private var wohnflaecheText = ""
    @State private var geleistetText = ""
    @State private var abgezogenText = ""

    init(abrechnung: Abrechnung? = nil) {
        self.abrechnung = abrechnung
        // Default-Zeitraum: das komplette Vorjahr — der häufigste Fall.
        let calendar = Calendar.current
        let jahr = calendar.component(.year, from: .now) - 1
        let beginn = calendar.date(from: DateComponents(year: jahr, month: 1, day: 1)) ?? .now
        let ende = calendar.date(from: DateComponents(year: jahr, month: 12, day: 31)) ?? .now
        _zeitraumBeginn = State(initialValue: abrechnung?.zeitraumBeginn ?? beginn)
        _zeitraumEnde = State(initialValue: abrechnung?.zeitraumEnde ?? ende)
        if let abrechnung {
            _titel = State(initialValue: abrechnung.titel)
            _zugangsdatum = State(initialValue: abrechnung.zugangsdatum)
            _wohnflaecheText = State(initialValue: Format.zahl(Decimal(abrechnung.wohnflaeche), nachkommastellen: 0))
            if let geleistet = abrechnung.vorauszahlungenGeleistet {
                _geleistetText = State(initialValue: Format.zahl(geleistet))
            }
            if let abgezogen = abrechnung.vorauszahlungenAbgezogen {
                _abgezogenText = State(initialValue: Format.zahl(abgezogen))
            }
        }
    }

    private var wohnflaeche: Double? {
        guard let dezimal = BetragParser.parse(wohnflaecheText) else { return nil }
        let wert = NSDecimalNumber(decimal: dezimal).doubleValue
        return wert > 0 && wert < 10_000 ? wert : nil
    }

    private var formOK: Bool {
        !titel.trimmingCharacters(in: .whitespaces).isEmpty
            && wohnflaeche != nil
            && zeitraumEnde > zeitraumBeginn
    }

    var body: some View {
        Form {
            Section("form.section.allgemein") {
                TextField("form.titel.placeholder", text: $titel)
                    .accessibilityIdentifier("form.titel")
                TextField("form.wohnflaeche.placeholder", text: $wohnflaecheText)
                    .keyboardType(.decimalPad)
                    .accessibilityIdentifier("form.wohnflaeche")
            }

            Section {
                DatePicker("form.zeitraumBeginn", selection: $zeitraumBeginn,
                           displayedComponents: .date)
                DatePicker("form.zeitraumEnde", selection: $zeitraumEnde,
                           displayedComponents: .date)
                DatePicker("form.zugang", selection: $zugangsdatum,
                           displayedComponents: .date)
            } header: {
                Text("form.section.zeitraum")
            } footer: {
                // Zugang ist fristenentscheidend — Hinweis direkt am Feld.
                Text("form.zugang.hinweis")
            }

            Section {
                TextField("form.vz.geleistet", text: $geleistetText)
                    .keyboardType(.decimalPad)
                TextField("form.vz.abgezogen", text: $abgezogenText)
                    .keyboardType(.decimalPad)
            } header: {
                Text("form.section.vorauszahlungen")
            } footer: {
                Text("form.vz.hinweis")
            }
        }
        .navigationTitle(abrechnung == nil ? "form.title.neu" : "form.title.bearbeiten")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("common.save") { save() }
                    .disabled(!formOK)
                    .accessibilityIdentifier("form.save")
            }
        }
    }

    private func save() {
        guard let flaeche = wohnflaeche else { return }
        let geleistet = BetragParser.parse(geleistetText)
        let abgezogen = BetragParser.parse(abgezogenText)
        let bereinigt = titel.trimmingCharacters(in: .whitespaces)

        if let abrechnung {
            abrechnung.titel = bereinigt
            abrechnung.zeitraumBeginn = zeitraumBeginn
            abrechnung.zeitraumEnde = zeitraumEnde
            abrechnung.zugangsdatum = zugangsdatum
            abrechnung.wohnflaeche = flaeche
            abrechnung.vorauszahlungenGeleistet = geleistet
            abrechnung.vorauszahlungenAbgezogen = abgezogen
        } else {
            let neu = Abrechnung(titel: bereinigt,
                                 zeitraumBeginn: zeitraumBeginn,
                                 zeitraumEnde: zeitraumEnde,
                                 zugangsdatum: zugangsdatum,
                                 wohnflaeche: flaeche,
                                 vorauszahlungenGeleistet: geleistet,
                                 vorauszahlungenAbgezogen: abgezogen)
            context.insert(neu)
        }
        try? context.save()
        Haptics.success()
        dismiss()
    }
}
