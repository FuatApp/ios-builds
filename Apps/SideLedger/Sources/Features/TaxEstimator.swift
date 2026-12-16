import Foundation

// =============================================================================
// Gesamte Schätz-/Rechenlogik als pure static functions (Formelsammlung §6 des
// Build-Prompts). Alle Geldwerte sind Cent-Integer; Zwischenrechnungen in Double.
//
// VEREINFACHUNGEN (bewusst, konservativ — eher zu viel zurücklegen als zu wenig):
// - zvE ≈ geschätzter Jahresgewinn. Sonderausgaben, Vorsorgeaufwendungen und
//   sonstige Abzüge werden ignoriert → zvE wird überschätzt → Steuer wird
//   überschätzt → konservative Rücklage (gewollt). Es gilt die Grundtabelle
//   (keine Zusammenveranlagung) — ebenfalls die konservativere Annahme.
// - Die Anrechnung der Gewerbesteuer auf die Einkommensteuer (§35 EStG, bis zum
//   4,0-fachen des Messbetrags) wird bewusst NICHT gegengerechnet → die
//   Gesamtschätzung fällt zu hoch aus → konservative Rücklage.
//
// BEWUSST WEGGELASSEN (§6.8):
// - Solidaritätszuschlag: Wegen der hohen Freigrenze (2026: festzusetzende ESt
//   bis 20.350 € bei Einzelveranlagung → Soli 0) fällt für die große Mehrheit
//   der Zielgruppe kein Soli an. Gleichzeitig überschätzen wir die ESt bereits
//   systematisch (keine Sonderausgaben/Vorsorge) und rechnen §35 nicht an —
//   die Puffer überdecken den Soli-Fall deutlich.
// - Kirchensteuer: Betrifft nur Kirchenmitglieder, Satz variiert nach Bundesland
//   (8/9 %) — eine weitere Einstellung widerspricht „eine Sache exzellent".
//   Auch hier fangen die konservativen Puffer das für typische Profile auf.
// - Konsequenz für alle Texte: Die App verspricht nirgends „exakte" Beträge,
//   immer nur eine „Schätzung".
// =============================================================================

/// Zusammenfassung eines Zeitraums für Dashboard, Report und Widget.
struct ReserveSummary: Equatable, Sendable {
    var grossCents = 0
    var vatReserveCents = 0
    /// ESt-Anteil der Rücklage (auf vollen Euro aufgerundet, in Cent).
    var incomeTaxReserveCents = 0
    /// GewSt-Anteil der Rücklage (Rest der kombinierten Rücklage, in Cent).
    var tradeTaxReserveCents = 0
    var totalReserveCents = 0
    /// „Gehören dir" — nie negativ (§6.6 / Edge §15).
    var yoursCents = 0
    var entryCount = 0
}

/// Jahresprognose (Pro-Sektion in Tab 2, §6.6).
struct YearProjection: Equatable, Sendable {
    var projectedProfitCents = 0
    var incomeTaxCents = 0
    var tradeTaxCents = 0
    var vatCents = 0
    var totalCents = 0
    /// True, wenn `expectedAnnualProfitCents` des Nutzers verwendet wurde
    /// (dann wird die USt NICHT hochgerechnet, sondern YTD gezeigt + Hinweis).
    var usesUserProfit = false
}

enum TaxEstimator {

    // MARK: - §6.1 Einkommensteuer-Grundtarif (Tarif 2026)

    /// Einkommensteuer nach §32a Abs. 1 EStG (Grundtabelle/Einzelveranlagung).
    /// Eingabe: zvE in Euro (Double aus der Prognose). zvE ≤ 0 → 0.
    /// zvE wird auf vollen Euro ABGERUNDET, das Ergebnis ebenfalls (wie §32a).
    static func incomeTax(zvE: Double) -> Int {
        guard zvE > 0 else { return 0 }
        let x = floor(zvE)
        guard x > Double(TaxTariff2026.grundfreibetrag) else { return 0 }

        let est: Double
        if x <= Double(TaxTariff2026.zone2UpperBound) {
            // Zone 2: y = (x − Grundfreibetrag) / 10.000; ESt = (a · y + b) · y
            let y = (x - Double(TaxTariff2026.grundfreibetrag)) / 10_000
            est = (TaxTariff2026.zone2CoeffA * y + TaxTariff2026.zone2CoeffB) * y
        } else if x <= Double(TaxTariff2026.zone3UpperBound) {
            // Zone 3: z = (x − Zone-2-Obergrenze) / 10.000; ESt = (a · z + b) · z + c
            let z = (x - Double(TaxTariff2026.zone2UpperBound)) / 10_000
            est = (TaxTariff2026.zone3CoeffA * z + TaxTariff2026.zone3CoeffB) * z
                + TaxTariff2026.zone3CoeffC
        } else if x <= Double(TaxTariff2026.zone4UpperBound) {
            // Zone 4 (Proportionalzone 42 %): ESt = Satz · x − Subtrahend
            est = TaxTariff2026.zone4Rate * x - TaxTariff2026.zone4Subtrahend
        } else {
            // Zone 5 („Reichensteuer" 45 %): ESt = Satz · x − Subtrahend
            est = TaxTariff2026.zone5Rate * x - TaxTariff2026.zone5Subtrahend
        }
        return Int(floor(max(0, est)))
    }

    // MARK: - §6.2 Rundung

    /// Rücklagen-Beträge werden zur Anzeige auf vollen Euro AUFGERUNDET (konservativ).
    /// Rückgabe in Cent.
    static func ceilEuroCents(fromEuro euro: Double) -> Int {
        guard euro > 0 else { return 0 }
        return Int(ceil(euro)) * 100
    }

    // MARK: - §6.3 Umsatzsteuer (nur .germanTariff)

    /// Aus dem Brutto-Zahlungseingang herausgerechnete USt (kaufmännisch gerundet).
    /// Kleinunternehmer §19 UStG → immer 0 (Flag wird bei der AUSWERTUNG geprüft,
    /// nicht an der gespeicherten Historie — Edge §15.5: Toggle wieder aus ⇒
    /// historische Sätze wirken wieder).
    static func vatCents(amountCents: Int, vatRateRaw: Int, isKleinunternehmer: Bool) -> Int {
        guard !isKleinunternehmer, vatRateRaw > 0 else { return 0 }
        let rate = Double(vatRateRaw)
        return Int((Double(amountCents) * rate / (100 + rate)).rounded())
    }

    /// Netto-Einnahme = Brutto − herausgerechnete USt.
    static func netCents(amountCents: Int, vatRateRaw: Int, isKleinunternehmer: Bool) -> Int {
        amountCents - vatCents(amountCents: amountCents,
                               vatRateRaw: vatRateRaw,
                               isKleinunternehmer: isKleinunternehmer)
    }

    /// USt-Rücklage eines Zeitraums = Summe der `ustCents` aller Einnahmen (exakt in Cent).
    static func vatReserveCents(entries: [IncomeEntry], isKleinunternehmer: Bool) -> Int {
        entries.reduce(0) {
            $0 + vatCents(amountCents: $1.amountCents,
                          vatRateRaw: $1.vatRateRaw,
                          isKleinunternehmer: isKleinunternehmer)
        }
    }

    static func grossCents(entries: [IncomeEntry]) -> Int {
        entries.reduce(0) { $0 + $1.amountCents }
    }

    static func netRevenueCents(entries: [IncomeEntry], isKleinunternehmer: Bool) -> Int {
        entries.reduce(0) {
            $0 + netCents(amountCents: $1.amountCents,
                          vatRateRaw: $1.vatRateRaw,
                          isKleinunternehmer: isKleinunternehmer)
        }
    }

    // MARK: - §6.4 Gewinnprognose

    /// Gewinn = Netto-Umsatz × (1 − Kostenquote/100). Die Kostenquote ist eine
    /// pauschale Betriebsausgaben-Annahme (Default 30 %).
    static func profitCents(netRevenueCents: Int, costRatioPercent: Double) -> Int {
        Int((Double(netRevenueCents) * (1 - costRatioPercent / 100)).rounded())
    }

    /// Prognostizierter Jahresgewinn: Nutzer-Eingabe gewinnt; sonst Hochrechnung
    /// `gewinnYTD × 365 / max(tageSeitJahresbeginn, 30)`. Der max(…, 30)-Dämpfer
    /// verhindert absurde Hochrechnungen in den ersten Januartagen.
    static func projectedAnnualProfitCents(profitYTDCents: Int,
                                           dayOfYear: Int,
                                           expectedAnnualProfitCents: Int) -> Int {
        if expectedAnnualProfitCents > 0 { return expectedAnnualProfitCents }
        guard profitYTDCents > 0 else { return 0 }
        return Int((Double(profitYTDCents) * 365 / Double(max(dayOfYear, 30))).rounded())
    }

    // MARK: - §6.5 Gewerbesteuer (optional)

    /// Vereinfacht: Gewerbeertrag ≈ prognostizierter Jahresgewinn.
    /// gewStJahr(€) = max(0, gewinn − 24.500) × 0,035 × (hebesatz / 100).
    /// 24.500 € = Freibetrag für Einzelunternehmer/Personengesellschaften (§11 Abs. 1 GewStG),
    /// 0,035 = Steuermesszahl 3,5 % (§11 Abs. 2 GewStG).
    /// Die Anrechnung nach §35 EStG wird bewusst NICHT gegengerechnet (konservativ, s.o.).
    static func tradeTaxEuro(annualProfitEuro: Double, multiplierPercent: Int, enabled: Bool) -> Double {
        guard enabled else { return 0 }
        return max(0, annualProfitEuro - 24_500) * 0.035 * (Double(multiplierPercent) / 100)
    }

    // MARK: - §6.6 Effektivsatz

    /// effSatz = (estJahr + gewStJahr) / prognoseGewinn (0, wenn kein Gewinn prognostiziert).
    static func effectiveRate(incomeTaxEuro: Int, tradeTaxEuro: Double, annualProfitEuro: Double) -> Double {
        guard annualProfitEuro > 0 else { return 0 }
        return (Double(incomeTaxEuro) + tradeTaxEuro) / annualProfitEuro
    }

    // MARK: - §6.6/§6.7 Zeitraums-Zusammenfassung (Dashboard/Report/Widget)

    /// Kernzahlen eines Zeitraums. Der Progressionssatz hängt am JAHRESgewinn,
    /// nicht am Zeitraum — deshalb werden zusätzlich die Jahres-Einnahmen übergeben.
    /// (Jahreswechsel-Edge §15.3: Aufrufer filtern immer mit `Calendar.current`
    /// relativ zum aktuellen Datum, nichts wird gecacht.)
    static func summary(periodEntries: [IncomeEntry],
                        yearEntries: [IncomeEntry],
                        settings: TaxSettingsSnapshot,
                        now: Date = .now,
                        calendar: Calendar = .current) -> ReserveSummary {
        var result = ReserveSummary()
        result.grossCents = grossCents(entries: periodEntries)
        result.entryCount = periodEntries.count

        switch settings.mode {
        case .flatRate:
            // §6.7: Rücklage = Betrag × Flat-Satz je Einnahme, dann Summe.
            let reserve = periodEntries.reduce(0) {
                $0 + flatReserveCents(amountCents: $1.amountCents,
                                      flatRatePercent: settings.flatRatePercent)
            }
            result.totalReserveCents = reserve
            result.yoursCents = max(0, result.grossCents - reserve)

        case .germanTariff:
            result.vatReserveCents = vatReserveCents(entries: periodEntries,
                                                     isKleinunternehmer: settings.isKleinunternehmer)

            // Jahres-Effektivsatz aus der Gewinnprognose (§6.4–§6.6).
            let dayOfYear = calendar.ordinality(of: .day, in: .year, for: now) ?? 1
            let netYear = netRevenueCents(entries: yearEntries,
                                          isKleinunternehmer: settings.isKleinunternehmer)
            let profitYTD = profitCents(netRevenueCents: netYear,
                                        costRatioPercent: settings.costRatioPercent)
            let projected = projectedAnnualProfitCents(profitYTDCents: profitYTD,
                                                       dayOfYear: dayOfYear,
                                                       expectedAnnualProfitCents: settings.expectedAnnualProfitCents)
            let profitEuro = Double(projected) / 100
            let est = incomeTax(zvE: profitEuro)
            let tradeTax = tradeTaxEuro(annualProfitEuro: profitEuro,
                                        multiplierPercent: settings.tradeTaxMultiplierPercent,
                                        enabled: settings.includeTradeTax)
            let effRate = effectiveRate(incomeTaxEuro: est,
                                        tradeTaxEuro: tradeTax,
                                        annualProfitEuro: profitEuro)
            let estRate = profitEuro > 0 ? Double(est) / profitEuro : 0

            // Gewinn des Zeitraums × Jahres-Effektivsatz, aufgerundet (§6.2/§6.6).
            let netPeriod = netRevenueCents(entries: periodEntries,
                                            isKleinunternehmer: settings.isKleinunternehmer)
            let periodProfitEuro = Double(profitCents(netRevenueCents: netPeriod,
                                                      costRatioPercent: settings.costRatioPercent)) / 100
            let combined = ceilEuroCents(fromEuro: periodProfitEuro * effRate)
            // Aufschlüsselung: ESt-Anteil separat aufgerundet, GewSt-Anteil als Rest —
            // so summieren sich die Zeilen exakt zur Gesamt-Rücklage aus der §6.6-Formel.
            let estPart = min(combined, ceilEuroCents(fromEuro: periodProfitEuro * estRate))
            result.incomeTaxReserveCents = estPart
            result.tradeTaxReserveCents = max(0, combined - estPart)
            result.totalReserveCents = combined + result.vatReserveCents
            result.yoursCents = max(0, result.grossCents - result.totalReserveCents)
        }
        return result
    }

    /// Jahresprognose (Pro, §6.6 letzter Absatz; Flat-Modus: §6.7 letzter Satz).
    /// Edge §15.6: `expectedAnnualProfitCents > 0` bei 0 Einnahmen ⇒ die Prognose
    /// zeigt trotzdem die Jahreswerte (das Dashboard zeigt dann Rücklage 0).
    static func yearProjection(yearEntries: [IncomeEntry],
                               settings: TaxSettingsSnapshot,
                               now: Date = .now,
                               calendar: Calendar = .current) -> YearProjection {
        var projection = YearProjection()
        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: now) ?? 1
        let dampedDays = Double(max(dayOfYear, 30))

        switch settings.mode {
        case .flatRate:
            let ytdReserve = yearEntries.reduce(0) {
                $0 + flatReserveCents(amountCents: $1.amountCents,
                                      flatRatePercent: settings.flatRatePercent)
            }
            projection.totalCents = Int((Double(ytdReserve) * 365 / dampedDays).rounded())

        case .germanTariff:
            projection.usesUserProfit = settings.expectedAnnualProfitCents > 0
            let netYear = netRevenueCents(entries: yearEntries,
                                          isKleinunternehmer: settings.isKleinunternehmer)
            let profitYTD = profitCents(netRevenueCents: netYear,
                                        costRatioPercent: settings.costRatioPercent)
            let projected = projectedAnnualProfitCents(profitYTDCents: profitYTD,
                                                       dayOfYear: dayOfYear,
                                                       expectedAnnualProfitCents: settings.expectedAnnualProfitCents)
            projection.projectedProfitCents = projected
            let profitEuro = Double(projected) / 100
            projection.incomeTaxCents = incomeTax(zvE: profitEuro) * 100
            projection.tradeTaxCents = ceilEuroCents(
                fromEuro: tradeTaxEuro(annualProfitEuro: profitEuro,
                                       multiplierPercent: settings.tradeTaxMultiplierPercent,
                                       enabled: settings.includeTradeTax))
            let vatYTD = vatReserveCents(entries: yearEntries,
                                         isKleinunternehmer: settings.isKleinunternehmer)
            projection.vatCents = projection.usesUserProfit
                ? vatYTD
                : Int((Double(vatYTD) * 365 / dampedDays).rounded())
            projection.totalCents = projection.incomeTaxCents
                + projection.tradeTaxCents
                + projection.vatCents
        }
        return projection
    }

    // MARK: - §6.7 Flat-Modus

    /// rücklage(entry) = amountCents × flatRatePercent / 100, kaufmännisch gerundet (Cent).
    static func flatReserveCents(amountCents: Int, flatRatePercent: Double) -> Int {
        Int((Double(amountCents) * flatRatePercent / 100).rounded())
    }

    // MARK: - Free-Limit (§7 Tab 1 / Edge §15.8)

    /// Anzahl Einnahmen im Kalendermonat des ÜBERGEBENEN Datums (nicht „heute" —
    /// rückdatierte Einträge zählen gegen ihren eigenen Monat).
    static func entryCount(inMonthOf date: Date, dates: [Date], calendar: Calendar = .current) -> Int {
        dates.filter { calendar.isDate($0, equalTo: date, toGranularity: .month) }.count
    }

    // MARK: - Betrags-Eingabe (§7 QuickAddSheet / Edge §15.1–15.2)

    /// Lokalisiertes Parsen der Betragseingabe → Cent.
    /// DE-Komma UND Punkt werden akzeptiert: ist das Locale-Dezimaltrennzeichen „,",
    /// wird vor dem Parsen „,"→„." normalisiert. Max. 2 Nachkommastellen,
    /// Wert > 0 und ≤ 9.999.999,99 — sonst `nil` (Sichern-Button bleibt deaktiviert).
    static func parseAmountCents(_ text: String, locale: Locale = .current) -> Int? {
        var raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        if locale.decimalSeparator == "," {
            raw = raw.replacingOccurrences(of: ",", with: ".")
        }
        guard let value = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")),
              value > 0 else { return nil }
        var scaled = value * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        guard rounded == scaled else { return nil }          // mehr als 2 Nachkommastellen
        let cents = NSDecimalNumber(decimal: rounded).intValue
        guard cents > 0, cents <= 999_999_999 else { return nil } // 9.999.999,99-Limit (§15.2)
        return cents
    }
}

// MARK: - Anzeige-Helfer

extension Int {
    /// Cent-Betrag als lokalisierte Währung (intern Cent-Integer, Anzeige `Decimal/100`, §2).
    func asCurrency(code: String) -> String {
        (Decimal(self) / 100).formatted(.currency(code: code))
    }
}
