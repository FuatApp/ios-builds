import SwiftUI
import SwiftData
import StudioKit

/// Tab 3 — StudioKit-`SettingsView` mit app-spezifischen Sektionen „Steuer-Schätzung"
/// und „Hinweis" (§7). Alle Werte liegen in `TaxSettings` (UserDefaults, §5.2).
struct AppSettingsView: View {
    @Environment(TaxSettings.self) private var settings
    @Environment(\.modelContext) private var context
    @State private var profitText = ""

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            SettingsView {
                // Gratisversion: Werbeplatz + iOS-Stand der Werbe-ID direkt unter „Pro freischalten".
                AdSlotSection(showsAdIDStatus: true)

                Section {
                    Picker("settings.mode", selection: $settings.mode) {
                        Text("settings.mode.german").tag(TaxMode.germanTariff)
                        Text("settings.mode.flat").tag(TaxMode.flatRate)
                    }
                    if settings.mode == .germanTariff {
                        HStack {
                            Text("settings.expectedProfit")
                            Spacer()
                            TextField(text: $profitText, prompt: Text(verbatim: "0")) {
                                Text("settings.expectedProfit")
                            }
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 140)
                        }
                        Stepper(value: $settings.costRatioPercent, in: 0...80, step: 5) {
                            HStack {
                                Text("settings.costRatio")
                                Spacer()
                                Text(verbatim: "\(Int(settings.costRatioPercent)) %")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else {
                        Stepper(value: $settings.flatRatePercent, in: 0...60, step: 1) {
                            HStack {
                                Text("settings.flatRate")
                                Spacer()
                                Text(verbatim: "\(Int(settings.flatRatePercent)) %")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("settings.section.tax")
                } footer: {
                    if settings.mode == .germanTariff {
                        Text("settings.expectedProfit.footer")
                    }
                }

                if settings.mode == .germanTariff {
                    Section {
                        Toggle("settings.kleinunternehmer", isOn: $settings.isKleinunternehmer)
                        if !settings.isKleinunternehmer {
                            VStack(alignment: .leading, spacing: StudioSpacing.xs) {
                                Text("settings.defaultVat")
                                Picker("settings.defaultVat", selection: $settings.defaultVatRate) {
                                    Text(verbatim: "19 %").tag(19)
                                    Text(verbatim: "7 %").tag(7)
                                }
                                .pickerStyle(.segmented)
                                .labelsHidden()
                            }
                        }
                        Toggle("settings.tradeTax", isOn: $settings.includeTradeTax)
                        if settings.includeTradeTax {
                            Stepper(value: $settings.tradeTaxMultiplierPercent, in: 200...900, step: 5) {
                                HStack {
                                    Text("settings.tradeTax.rate")
                                    Spacer()
                                    Text(verbatim: "\(settings.tradeTaxMultiplierPercent) %")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    } footer: {
                        if settings.includeTradeTax {
                            // §6.5: §35-EStG-Fußnote (bewusst nicht angerechnet — konservativ).
                            Text("settings.tradeTax.footer")
                        }
                    }
                }

                Section {
                    Text("disclaimer.short")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                    Text("settings.notice.privacy")
                        .font(.studioCaption)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("settings.section.notice")
                }
            }
        }
        .onAppear {
            profitText = settings.expectedAnnualProfitCents > 0
                ? Self.editText(cents: settings.expectedAnnualProfitCents)
                : ""
        }
        .onChange(of: profitText) { _, new in
            // Leer/unparsebar ⇒ 0 ⇒ automatische Hochrechnung (§6.4).
            settings.expectedAnnualProfitCents = TaxEstimator.parseAmountCents(new) ?? 0
        }
        .onChange(of: settings.snapshot) { _, snapshot in
            // §10: Widget nach jeder Settings-Änderung aktualisieren.
            WidgetBridge.refresh(context, settings: snapshot)
        }
    }

    private static func editText(cents: Int) -> String {
        (Decimal(cents) / 100).formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }
}
