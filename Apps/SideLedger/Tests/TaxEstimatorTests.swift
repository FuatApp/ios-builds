import Testing
import Foundation
@testable import SideLedger

// Pflicht-Testfälle aus §14.1 des Build-Prompts — Erwartungswerte mit den
// Tarif-Konstanten aus §6.1 (TaxTariff2026) nachgerechnet.

@Suite("Tarif §32a EStG 2026", .timeLimit(.minutes(1)))
struct TariffTests {

    @Test(arguments: [
        (zvE: -5_000.0, expected: 0),        // Guard
        (zvE: 0.0, expected: 0),             // Zone 1
        (zvE: 12_096.0, expected: 0),        // Zone 1 (2025er-Grundfreibetrag, unter 12.348)
        (zvE: 12_348.0, expected: 0),        // Zone 1 (obere Grenze)
        (zvE: 12_349.0, expected: 0),        // Zone 2 (0,14 € → abgerundet 0)
        (zvE: 17_799.0, expected: 1_034),    // Zone 2 (obere Grenze, Stetigkeit zu 1.034,87)
        (zvE: 17_800.0, expected: 1_035),    // Zone 3 (untere Grenze)
        (zvE: 20_000.0, expected: 1_570),    // Zone 3
        (zvE: 50_000.0, expected: 10_548),   // Zone 3
        (zvE: 69_878.0, expected: 18_213),   // Zone 3 (obere Grenze)
        (zvE: 69_879.0, expected: 18_213),   // Zone 4 (Stetigkeit)
        (zvE: 100_000.0, expected: 30_864),  // Zone 4
        (zvE: 277_825.0, expected: 105_550), // Zone 4 (obere Grenze)
        (zvE: 277_826.0, expected: 105_551), // Zone 5 (Stetigkeit: +1 €)
        (zvE: 300_000.0, expected: 115_529)  // Zone 5
    ])
    func incomeTaxMatchesTariff(testCase: (zvE: Double, expected: Int)) {
        #expect(TaxEstimator.incomeTax(zvE: testCase.zvE) == testCase.expected)
    }

    @Test func zvEIsFlooredToFullEuro() {
        #expect(TaxEstimator.incomeTax(zvE: 20_000.99) == TaxEstimator.incomeTax(zvE: 20_000))
    }
}

@Suite("USt-Herausrechnung §6.3", .timeLimit(.minutes(1)))
struct VatTests {

    @Test func standardRateExtractsVat() {
        // 1.190,00 € brutto @19 % → 190,00 € USt
        #expect(TaxEstimator.vatCents(amountCents: 119_000, vatRateRaw: 19, isKleinunternehmer: false) == 19_000)
    }

    @Test func reducedRateExtractsVat() {
        // 856,00 € brutto @7 % → 56,00 € USt
        #expect(TaxEstimator.vatCents(amountCents: 85_600, vatRateRaw: 7, isKleinunternehmer: false) == 5_600)
    }

    @Test func zeroRateIsZero() {
        #expect(TaxEstimator.vatCents(amountCents: 123_456, vatRateRaw: 0, isKleinunternehmer: false) == 0)
    }

    @Test func kleinunternehmerFlagOverridesStoredRate() {
        // Kleinunternehmer-Flag ⇒ Gesamt-USt 0 trotz vatRateRaw == 19 (§15.5).
        let entries = [
            IncomeEntry(amountCents: 119_000, vatRateRaw: 19),
            IncomeEntry(amountCents: 85_600, vatRateRaw: 7)
        ]
        #expect(TaxEstimator.vatReserveCents(entries: entries, isKleinunternehmer: true) == 0)
        #expect(TaxEstimator.vatReserveCents(entries: entries, isKleinunternehmer: false) == 24_600)
    }

    @Test func netIsGrossMinusVat() {
        #expect(TaxEstimator.netCents(amountCents: 119_000, vatRateRaw: 19, isKleinunternehmer: false) == 100_000)
    }
}

@Suite("Gewinnprognose §6.4", .timeLimit(.minutes(1)))
struct ProfitProjectionTests {

    @Test func costRatioReducesNetRevenue() {
        // Netto 1.000.000 Cent, Kostenquote 30 → Gewinn YTD 700.000 Cent.
        #expect(TaxEstimator.profitCents(netRevenueCents: 1_000_000, costRatioPercent: 30) == 700_000)
    }

    @Test func projectionScalesByDayOfYear() {
        // Tag 73 ⇒ ×365/73 = ×5.
        #expect(TaxEstimator.projectedAnnualProfitCents(profitYTDCents: 700_000,
                                                        dayOfYear: 73,
                                                        expectedAnnualProfitCents: 0) == 3_500_000)
    }

    @Test func earlyJanuaryDamperApplies() {
        // Tag 10 ⇒ Dämpfer max(10, 30) = 30 ⇒ ×365/30.
        let projected = TaxEstimator.projectedAnnualProfitCents(profitYTDCents: 700_000,
                                                                dayOfYear: 10,
                                                                expectedAnnualProfitCents: 0)
        #expect(projected == 8_516_667)
    }

    @Test func userValueOverridesProjection() {
        #expect(TaxEstimator.projectedAnnualProfitCents(profitYTDCents: 700_000,
                                                        dayOfYear: 73,
                                                        expectedAnnualProfitCents: 4_000_000) == 4_000_000)
    }

    @Test func noIncomeAndNoUserValueMeansZero() {
        let projected = TaxEstimator.projectedAnnualProfitCents(profitYTDCents: 0,
                                                                dayOfYear: 100,
                                                                expectedAnnualProfitCents: 0)
        #expect(projected == 0)
        #expect(TaxEstimator.effectiveRate(incomeTaxEuro: 0, tradeTaxEuro: 0, annualProfitEuro: 0) == 0)
    }
}

@Suite("Gewerbesteuer §6.5", .timeLimit(.minutes(1)))
struct TradeTaxTests {

    @Test func belowAllowanceIsZero() {
        #expect(TaxEstimator.tradeTaxEuro(annualProfitEuro: 24_500, multiplierPercent: 400, enabled: true) == 0)
    }

    @Test func standardMultiplierExample() {
        // (50.000 − 24.500) × 0,035 × 4,0 = 3.570 €
        let tax = TaxEstimator.tradeTaxEuro(annualProfitEuro: 50_000, multiplierPercent: 400, enabled: true)
        #expect(abs(tax - 3_570.0) < 0.001)
    }

    @Test func higherMultiplierExample() {
        // (80.000 − 24.500) × 0,035 × 4,9 = 9.518,25 €
        let tax = TaxEstimator.tradeTaxEuro(annualProfitEuro: 80_000, multiplierPercent: 490, enabled: true)
        #expect(abs(tax - 9_518.25) < 0.001)
    }

    @Test func disabledToggleIsZero() {
        #expect(TaxEstimator.tradeTaxEuro(annualProfitEuro: 80_000, multiplierPercent: 490, enabled: false) == 0)
    }
}

@Suite("Effektivsatz & Rücklage §6.6", .timeLimit(.minutes(1)))
struct EffectiveRateTests {

    private var settings: TaxSettingsSnapshot {
        var snapshot = TaxSettingsSnapshot()
        snapshot.mode = .germanTariff
        snapshot.expectedAnnualProfitCents = 5_000_000 // 50.000 € (Nutzerwert)
        snapshot.costRatioPercent = 0
        snapshot.isKleinunternehmer = false
        snapshot.includeTradeTax = false
        return snapshot
    }

    @Test func effectiveRateForFiftyThousand() {
        // effSatz = 10.548 / 50.000 = 0,21096
        let rate = TaxEstimator.effectiveRate(incomeTaxEuro: TaxEstimator.incomeTax(zvE: 50_000),
                                              tradeTaxEuro: 0,
                                              annualProfitEuro: 50_000)
        #expect(abs(rate - 0.21096) < 0.000001)
    }

    @Test func reserveIsCeiledToFullEuro() {
        // gewinnYTD 10.000 € ⇒ ESt-Rücklage = ceil(10.000 × 0,21096) = ceil(2.109,60) = 2.110 €.
        let entries = [IncomeEntry(amountCents: 1_000_000, vatRateRaw: 0)]
        let summary = TaxEstimator.summary(periodEntries: entries,
                                           yearEntries: entries,
                                           settings: settings)
        #expect(summary.incomeTaxReserveCents == 211_000)
        #expect(summary.totalReserveCents == 211_000)
        #expect(summary.yoursCents == 1_000_000 - 211_000)
    }

    @Test func yoursIsNeverNegative() {
        // Winziger Brutto-Betrag + hohe Gewinnvorgabe: ceil auf vollen Euro (100 Cent)
        // übersteigt die Einnahme (50 Cent) ⇒ „gehört dir" wird auf 0 begrenzt.
        let entries = [IncomeEntry(amountCents: 50, vatRateRaw: 0)]
        let summary = TaxEstimator.summary(periodEntries: entries,
                                           yearEntries: entries,
                                           settings: settings)
        #expect(summary.totalReserveCents > summary.grossCents)
        #expect(summary.yoursCents == 0)
    }

    @Test func noEntriesMeansZeroReserve() {
        // §15.6: Nutzer-Gewinnvorgabe, aber 0 Einnahmen ⇒ Dashboard-Rücklage 0,
        // Jahresprognose zeigt trotzdem die Jahreswerte.
        let summary = TaxEstimator.summary(periodEntries: [], yearEntries: [], settings: settings)
        #expect(summary.totalReserveCents == 0)
        #expect(summary.yoursCents == 0)

        let projection = TaxEstimator.yearProjection(yearEntries: [], settings: settings)
        #expect(projection.projectedProfitCents == 5_000_000)
        #expect(projection.incomeTaxCents == 10_548 * 100)
        #expect(projection.usesUserProfit)
    }
}

@Suite("Flat-Modus §6.7", .timeLimit(.minutes(1)))
struct FlatRateTests {

    @Test func thirtyPercent() {
        #expect(TaxEstimator.flatReserveCents(amountCents: 100_000, flatRatePercent: 30) == 30_000)
    }

    @Test func roundsCommercially() {
        // 33.333 × 0,15 = 4.999,95 ⇒ kaufmännisch 5.000.
        #expect(TaxEstimator.flatReserveCents(amountCents: 33_333, flatRatePercent: 15) == 5_000)
    }

    @Test func summaryUsesFlatRate() {
        var snapshot = TaxSettingsSnapshot()
        snapshot.mode = .flatRate
        snapshot.flatRatePercent = 30
        let entries = [
            IncomeEntry(amountCents: 100_000, vatRateRaw: 0),
            IncomeEntry(amountCents: 33_333, vatRateRaw: 0)
        ]
        let summary = TaxEstimator.summary(periodEntries: entries,
                                           yearEntries: entries,
                                           settings: snapshot)
        // 30.000 + 10.000 (kaufmännisch aus 9.999,9) — je Einnahme gerundet, dann summiert.
        #expect(summary.totalReserveCents == 30_000 + 10_000)
        #expect(summary.vatReserveCents == 0)
        #expect(summary.yoursCents == 133_333 - 40_000)
    }
}

@Suite("Monatsgrenzen & Free-Limit §14.1/§15.8", .timeLimit(.minutes(1)))
struct MonthBoundaryTests {
    private let calendar = Calendar.current

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    @Test func marchAndAprilCountSeparately() {
        let dates = [date(2026, 3, 31), date(2026, 4, 1)]
        #expect(TaxEstimator.entryCount(inMonthOf: date(2026, 3, 31), dates: dates, calendar: calendar) == 1)
        #expect(TaxEstimator.entryCount(inMonthOf: date(2026, 4, 1), dates: dates, calendar: calendar) == 1)
    }

    @Test func fullMonthCountsTen() {
        let dates = (1...10).map { date(2026, 5, $0) }
        #expect(TaxEstimator.entryCount(inMonthOf: date(2026, 5, 20), dates: dates, calendar: calendar) == 10)
    }
}

@Suite("Betrags-Parsing §7/§15", .timeLimit(.minutes(1)))
struct AmountParsingTests {
    private let german = Locale(identifier: "de_DE")
    private let english = Locale(identifier: "en_US")

    @Test func parsesGermanComma() {
        #expect(TaxEstimator.parseAmountCents("1234,56", locale: german) == 123_456)
    }

    @Test func parsesDotInGermanLocaleToo() {
        #expect(TaxEstimator.parseAmountCents("1234.56", locale: german) == 123_456)
    }

    @Test func parsesEnglishDot() {
        #expect(TaxEstimator.parseAmountCents("1234.56", locale: english) == 123_456)
    }

    @Test func rejectsZeroNegativeAndJunk() {
        #expect(TaxEstimator.parseAmountCents("0", locale: english) == nil)
        #expect(TaxEstimator.parseAmountCents("-5", locale: english) == nil)
        #expect(TaxEstimator.parseAmountCents("", locale: english) == nil)
        #expect(TaxEstimator.parseAmountCents("abc", locale: english) == nil)
    }

    @Test func rejectsMoreThanTwoFractionDigits() {
        #expect(TaxEstimator.parseAmountCents("12.345", locale: english) == nil)
    }

    @Test func enforcesUpperLimit() {
        #expect(TaxEstimator.parseAmountCents("9999999.99", locale: english) == 999_999_999)
        #expect(TaxEstimator.parseAmountCents("10000000.00", locale: english) == nil)
    }
}
