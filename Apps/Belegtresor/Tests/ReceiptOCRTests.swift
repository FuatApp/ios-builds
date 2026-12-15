import Testing
import Foundation
@testable import Belegtresor

/// Tests der puren Extraktions-Heuristik (`ReceiptOCR.extract`) — deterministisch:
/// fester Kalender (gregorianisch, Europe/Berlin) und festes `now`.
@Suite("ReceiptOCR")
struct ReceiptOCRTests {

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin") ?? .current
        return cal
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    /// Festes "heute" für alle Tests.
    private var now: Date { date(2026, 7, 14) }

    private func extract(_ lines: [String]) -> ReceiptOCR.Extraction {
        ReceiptOCR.extract(from: lines, now: now, calendar: calendar)
    }

    // MARK: - Deutscher Kassenbon

    @Test func germanReceipt_totalAndDate() {
        let result = extract([
            "EDEKA Markt Frankfurt",
            "Bon-Nr. 4711",
            "Datum: 12.06.2026 14:23",
            "Milch 1,29",
            "Fernseher 1.299,00",
            "Summe 1.300,29 EUR",
            "MwSt 19% 207,57",
        ])
        #expect(result.price == Decimal(string: "1300.29"))
        #expect(result.purchaseDate == date(2026, 6, 12))
    }

    @Test func keywordLineBeatsLargerLineItem() {
        // Einzelposten ist größer als die Summe (Rabatt) — Keyword-Zeile gewinnt trotzdem.
        let result = extract([
            "Notebook 1.499,00",
            "Rabatt -200,00",
            "Zu zahlen 1.299,00",
        ])
        #expect(result.price == Decimal(1299))
    }

    @Test func taxLineIsNotPreferred() {
        // "MwSt ... Betrag" darf die Keyword-Bevorzugung nicht kapern.
        let result = extract([
            "Gesamt 119,00",
            "MwSt-Betrag 19,00",
        ])
        #expect(result.price == Decimal(119))
    }

    // MARK: - Englische Rechnung

    @Test func englishInvoice_totalAndSlashDate() {
        let result = extract([
            "Best Buy Store 221",
            "07/03/2026",
            "Subtotal 1,199.00",
            "Tax 96.00",
            "Total 1,295.00",
        ])
        #expect(result.price == Decimal(1295))
        #expect(result.purchaseDate == date(2026, 7, 3))    // US: Monat/Tag
    }

    @Test func slashDate_dayFirstWhenUnambiguous() {
        let result = extract(["Receipt 28/02/2026", "Total 10,00"])
        #expect(result.purchaseDate == date(2026, 2, 28))
    }

    @Test func isoDate() {
        let result = extract(["2026-06-30", "Summe 5,00"])
        #expect(result.purchaseDate == date(2026, 6, 30))
    }

    // MARK: - Datums-Plausibilität

    @Test func futureDateIgnored() {
        // Garantie-Ende auf dem Beleg liegt in der Zukunft — darf nie Kaufdatum werden.
        let result = extract(["Kauf 01.07.2026", "Garantie bis 01.07.2028"])
        #expect(result.purchaseDate == date(2026, 7, 1))
    }

    @Test func onlyFutureDates_noDate() {
        let result = extract(["Liefertermin 01.09.2026"])
        #expect(result.purchaseDate == nil)
    }

    @Test func ancientDateIgnored() {
        let result = extract(["gegründet 01.01.1995", "Datum 10.07.2026"])
        #expect(result.purchaseDate == date(2026, 7, 10))
    }

    @Test func mostFrequentDateWins() {
        // Kaufdatum steht mehrfach (Kopf + Fuß), ein Abweichler stört nicht.
        let result = extract([
            "01.06.2026",
            "Rückgabe bis 15.06.2026",
            "Gedruckt 01.06.2026",
        ])
        #expect(result.purchaseDate == date(2026, 6, 1))
    }

    @Test func twoDigitYear() {
        let result = extract(["12.06.26 14:23"])
        #expect(result.purchaseDate == date(2026, 6, 12))
    }

    // MARK: - Preis-Plausibilität

    @Test func dateIsNotAPrice() {
        // "14.07" aus "14.07.2026" darf kein Preis werden.
        let result = extract(["Datum 14.07.2026", "Summe 9,99"])
        #expect(result.price == Decimal(string: "9.99"))
    }

    @Test func twoDigitYearDateIsNotAPrice() {
        // "06.26" aus "12.06.26" darf kein Preis werden (Lookbehind).
        let result = extract(["12.06.26", "Summe 4,99"])
        #expect(result.price == Decimal(string: "4.99"))
    }

    @Test func percentIsNotAPrice() {
        let result = extract(["MwSt 19,00 %"])
        #expect(result.price == nil)
    }

    @Test func integersAreNotPrices() {
        // Bon-/Kundennummern ohne Nachkommastellen sind keine Beträge.
        let result = extract(["Kunde 10245", "Bon 4711"])
        #expect(result.price == nil)
    }

    @Test func emptyLines_emptyExtraction() {
        let result = extract([])
        #expect(result.isEmpty)
    }
}
