import Foundation
import Observation

/// Zwei Berechnungsmodi (§2): DE-Tarif vs. generischer Flat-Satz.
enum TaxMode: String, Codable, CaseIterable {
    case germanTariff   // §32a EStG 2026 + USt + optional GewSt
    case flatRate       // generisch: fester Prozentsatz auf jede Einnahme
}

/// Unveränderlicher Werte-Schnappschuss der Einstellungen für die pure Rechenlogik
/// (`TaxEstimator`) und für Tests — kein Zugriff auf UserDefaults nötig.
struct TaxSettingsSnapshot: Equatable, Sendable {
    var mode: TaxMode = .germanTariff
    var expectedAnnualProfitCents = 0
    var costRatioPercent: Double = 30
    var isKleinunternehmer = false
    var defaultVatRate = 19
    var includeTradeTax = false
    var tradeTaxMultiplierPercent = 400
    var flatRatePercent: Double = 30

    /// Währungsanzeige (§2): `germanTariff` immer EUR; `flatRate` nutzt die Locale-Währung.
    var currencyCode: String {
        mode == .germanTariff ? "EUR" : (Locale.current.currency?.identifier ?? "EUR")
    }
}

/// Einstellungen der Steuer-Schätzung (§5.2). @Observable, Werte in UserDefaults —
/// KEIN SwiftData. Wird in `RootTabView` als `@State` erzeugt und per `.environment` gereicht.
@MainActor
@Observable
final class TaxSettings {

    private enum Keys {
        static let mode = "tax.mode"
        static let expectedProfit = "tax.expectedAnnualProfitCents"
        static let costRatio = "tax.costRatioPercent"
        static let kleinunternehmer = "tax.isKleinunternehmer"
        static let defaultVat = "tax.defaultVatRate"
        static let includeTradeTax = "tax.includeTradeTax"
        static let tradeTaxMultiplier = "tax.tradeTaxMultiplierPercent"
        static let flatRate = "tax.flatRatePercent"
        static let modeInitialized = "tax.modeInitialized"
    }

    @ObservationIgnored private let defaults: UserDefaults

    var mode: TaxMode {
        didSet { defaults.set(mode.rawValue, forKey: Keys.mode) }
    }
    /// 0 = nicht gesetzt ⇒ Hochrechnung (§6.4).
    var expectedAnnualProfitCents: Int {
        didSet { defaults.set(expectedAnnualProfitCents, forKey: Keys.expectedProfit) }
    }
    var costRatioPercent: Double {
        didSet { defaults.set(costRatioPercent, forKey: Keys.costRatio) }
    }
    var isKleinunternehmer: Bool {
        didSet { defaults.set(isKleinunternehmer, forKey: Keys.kleinunternehmer) }
    }
    var defaultVatRate: Int {
        didSet { defaults.set(defaultVatRate, forKey: Keys.defaultVat) }
    }
    var includeTradeTax: Bool {
        didSet { defaults.set(includeTradeTax, forKey: Keys.includeTradeTax) }
    }
    var tradeTaxMultiplierPercent: Int {
        didSet { defaults.set(tradeTaxMultiplierPercent, forKey: Keys.tradeTaxMultiplier) }
    }
    var flatRatePercent: Double {
        didSet { defaults.set(flatRatePercent, forKey: Keys.flatRate) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // §2: Der Modus-Default wird EINMALIG beim ersten Start aus der Region abgeleitet
        // und persistiert; danach ändert ein Locale-Wechsel den Modus nicht mehr (§15.4).
        if !defaults.bool(forKey: Keys.modeInitialized) {
            let initial: TaxMode = Locale.current.region?.identifier == "DE" ? .germanTariff : .flatRate
            defaults.set(initial.rawValue, forKey: Keys.mode)
            defaults.set(true, forKey: Keys.modeInitialized)
        }
        self.mode = TaxMode(rawValue: defaults.string(forKey: Keys.mode) ?? "") ?? .flatRate
        self.expectedAnnualProfitCents = defaults.integer(forKey: Keys.expectedProfit)
        self.costRatioPercent = defaults.object(forKey: Keys.costRatio) as? Double ?? 30
        self.isKleinunternehmer = defaults.bool(forKey: Keys.kleinunternehmer)
        self.defaultVatRate = defaults.object(forKey: Keys.defaultVat) as? Int ?? 19
        self.includeTradeTax = defaults.bool(forKey: Keys.includeTradeTax)
        self.tradeTaxMultiplierPercent = defaults.object(forKey: Keys.tradeTaxMultiplier) as? Int ?? 400
        self.flatRatePercent = defaults.object(forKey: Keys.flatRate) as? Double ?? 30
    }

    /// Werte-Schnappschuss für `TaxEstimator`/`WidgetBridge`.
    var snapshot: TaxSettingsSnapshot {
        TaxSettingsSnapshot(mode: mode,
                            expectedAnnualProfitCents: expectedAnnualProfitCents,
                            costRatioPercent: costRatioPercent,
                            isKleinunternehmer: isKleinunternehmer,
                            defaultVatRate: defaultVatRate,
                            includeTradeTax: includeTradeTax,
                            tradeTaxMultiplierPercent: tradeTaxMultiplierPercent,
                            flatRatePercent: flatRatePercent)
    }
}
