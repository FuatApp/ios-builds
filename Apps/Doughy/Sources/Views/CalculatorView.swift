import SwiftUI
import SwiftData
import StudioKit

/// Tab 3 — Bäcker-Prozent-Rechner, live rechnend. Zwei Modi: Ziel-Teigmenge und
/// „ich habe X g Starter übrig" (Umkehrfunktion). Presets sind Pro; der Rechner
/// selbst bleibt komplett frei (3.1.1).
struct CalculatorView: View {
    private enum Mode: Hashable {
        case target
        case leftover
    }

    @Environment(SubscriptionManager.self) private var subs
    @State private var mode: Mode = .target
    @State private var targetDough: Double = 900
    @State private var leftoverStarter: Double = 100
    @State private var hydration: Double = 75
    @State private var starterPercent: Double = 20
    @State private var saltPercent: Double = 2
    @State private var showPaywall = false
    @State private var showSaveBake = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: StudioSpacing.lg) {
                    Picker("calc.mode", selection: $mode) {
                        Text("calc.mode.target").tag(Mode.target)
                        Text("calc.mode.leftover").tag(Mode.leftover)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("calc.mode.picker")

                    inputCard
                    presetRow
                    if let recipe {
                        resultCard(recipe)
                        Button {
                            showSaveBake = true
                        } label: {
                            Label("calc.saveAsBake", systemImage: "birthday.cake")
                        }
                        .buttonStyle(.studioSecondary)
                        .accessibilityIdentifier("calc.saveAsBake")
                    } else {
                        StudioCard {
                            Label("calc.invalid", systemImage: "exclamationmark.triangle")
                                .font(.studioBody)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(StudioSpacing.md)
                .padding(.bottom, StudioSpacing.xl)
            }
            .navigationTitle("tab.calculator")
            // Gratisversion: Werbestreifen unter dem Rechner, nie hinter Paywall oder Formular.
            .crumbStrip(suppressed: showPaywall || showSaveBake)
        }
        .paywall(isPresented: $showPaywall)
        .sheet(isPresented: $showSaveBake) {
            AddEditBakeView(bake: nil, prefilledHydration: hydration)
        }
    }

    private var recipe: DoughCalculator.Recipe? {
        switch mode {
        case .target:
            return DoughCalculator.recipe(targetDoughG: targetDough,
                                          hydrationPercent: hydration,
                                          starterPercent: starterPercent,
                                          saltPercent: saltPercent)
        case .leftover:
            return DoughCalculator.recipeUsingStarter(starterG: leftoverStarter,
                                                      hydrationPercent: hydration,
                                                      starterPercent: starterPercent,
                                                      saltPercent: saltPercent)
        }
    }

    // MARK: - Eingaben

    private var inputCard: some View {
        StudioCard {
            VStack(spacing: StudioSpacing.md) {
                if mode == .target {
                    slider(titleKey: "calc.targetDough",
                           value: $targetDough, range: 300...3_000, step: 50,
                           format: gramText, a11y: "calc.slider.target")
                } else {
                    slider(titleKey: "calc.leftoverStarter",
                           value: $leftoverStarter, range: 20...500, step: 10,
                           format: gramText, a11y: "calc.slider.leftover")
                }
                slider(titleKey: "calc.hydration",
                       value: $hydration, range: 50...100, step: 1,
                       format: percentText, a11y: "calc.slider.hydration")
                slider(titleKey: "calc.starterShare",
                       value: $starterPercent, range: 5...50, step: 1,
                       format: percentText, a11y: "calc.slider.starter")
                slider(titleKey: "calc.salt",
                       value: $saltPercent, range: 0...4, step: 0.1,
                       format: percentDecimalText, a11y: "calc.slider.salt")
            }
        }
    }

    private func slider(titleKey: LocalizedStringKey, value: Binding<Double>,
                        range: ClosedRange<Double>, step: Double,
                        format: (Double) -> String, a11y: String) -> some View {
        VStack(spacing: StudioSpacing.xs) {
            HStack {
                Text(titleKey).font(.studioBody)
                Spacer()
                Text(verbatim: format(value.wrappedValue))
                    .font(.studioHeadline)
                    .monospacedDigit()
            }
            Slider(value: value, in: range, step: step)
                .accessibilityIdentifier(a11y)
                .accessibilityLabel(Text(titleKey))
                .accessibilityValue(Text(verbatim: format(value.wrappedValue)))
        }
    }

    // MARK: - Presets (Pro)

    private var presetRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: StudioSpacing.sm) {
                ForEach(DoughCalculator.presets) { preset in
                    Button {
                        applyPreset(preset)
                    } label: {
                        HStack(spacing: StudioSpacing.xs) {
                            if !subs.isPro {
                                Image(systemName: "lock.fill").font(.caption2)
                            }
                            Text(LocalizedStringKey(preset.nameKey))
                                .font(.studioCaption.weight(.semibold))
                        }
                        .padding(.horizontal, StudioSpacing.sm)
                        .padding(.vertical, StudioSpacing.xs)
                        .background(Capsule().fill(Color.studioSecondaryBackground))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("calc.preset.\(preset.id)")
                }
            }
            .padding(.horizontal, StudioSpacing.xs)
        }
    }

    private func applyPreset(_ preset: DoughCalculator.Preset) {
        ProActionGate(subs).run($showPaywall) {
            withAnimation(.snappy) {
                hydration = preset.hydrationPercent
                starterPercent = preset.starterPercent
                saltPercent = preset.saltPercent
            }
            Haptics.selection()
        }
    }

    // MARK: - Ergebnis

    private func resultCard(_ recipe: DoughCalculator.Recipe) -> some View {
        StudioCard {
            VStack(alignment: .leading, spacing: StudioSpacing.sm) {
                Text("calc.result.title")
                    .font(.studioHeadline)
                resultRow(labelKey: "calc.result.flour", symbol: "circle.grid.2x2",
                          grams: recipe.flourG)
                resultRow(labelKey: "calc.result.water", symbol: "drop.fill",
                          grams: recipe.waterG)
                resultRow(labelKey: "calc.result.starter", symbol: "face.smiling",
                          grams: recipe.starterG)
                resultRow(labelKey: "calc.result.salt", symbol: "sparkles",
                          grams: recipe.saltG)
                Divider()
                resultRow(labelKey: "calc.result.total", symbol: "sum",
                          grams: recipe.totalG)
                Text("calc.result.footer")
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func resultRow(labelKey: LocalizedStringKey, symbol: String,
                           grams: Int) -> some View {
        HStack {
            Label(labelKey, systemImage: symbol)
                .font(.studioBody)
            Spacer()
            Text(verbatim: gramText(Double(grams)))
                .font(.studioHeadline)
                .monospacedDigit()
        }
    }

    // MARK: - Formatierung

    private func gramText(_ value: Double) -> String {
        String(format: NSLocalizedString("unit.grams %lld", comment: ""),
               Int(value.rounded()))
    }

    private func percentText(_ value: Double) -> String {
        "\(Int(value.rounded())) %"
    }

    private func percentDecimalText(_ value: Double) -> String {
        String(format: "%.1f %%", value)
    }
}
