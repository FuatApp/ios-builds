import Testing
import Foundation
@testable import Belegtresor

@Suite("PriceParser")
struct PriceParserTests {

    // MARK: - Deutsche Schreibweise

    @Test func german_thousandsAndDecimals() {
        #expect(PriceParser.parse("1.234,56") == Decimal(string: "1234.56"))
    }

    @Test func german_decimalsOnly() {
        #expect(PriceParser.parse("12,99") == Decimal(string: "12.99"))
    }

    @Test func german_thousandsOnly() {
        #expect(PriceParser.parse("1.234") == Decimal(1234))
    }

    @Test func german_millions() {
        #expect(PriceParser.parse("1.234.567,89") == Decimal(string: "1234567.89"))
    }

    // MARK: - Englische Schreibweise

    @Test func english_thousandsAndDecimals() {
        #expect(PriceParser.parse("1,234.56") == Decimal(string: "1234.56"))
    }

    @Test func english_decimalsOnly() {
        #expect(PriceParser.parse("12.99") == Decimal(string: "12.99"))
    }

    @Test func english_thousandsOnly() {
        #expect(PriceParser.parse("1,234") == Decimal(1234))
    }

    @Test func english_multipleThousandGroups() {
        #expect(PriceParser.parse("1,234,567") == Decimal(1234567))
    }

    // MARK: - Währung, Leerzeichen, Ränder

    @Test func currencySymbolsAndSpacesIgnored() {
        #expect(PriceParser.parse("€ 1.299,00") == Decimal(1299))
        #expect(PriceParser.parse("1 300,29 EUR") == Decimal(string: "1300.29"))
        #expect(PriceParser.parse("$49.99") == Decimal(string: "49.99"))
    }

    @Test func plainInteger() {
        #expect(PriceParser.parse("1234") == Decimal(1234))
    }

    @Test func singleDecimalDigit() {
        #expect(PriceParser.parse("1234.5") == Decimal(string: "1234.5"))
    }

    @Test func emptyAndGarbage() {
        #expect(PriceParser.parse("") == nil)
        #expect(PriceParser.parse("   ") == nil)
        #expect(PriceParser.parse("abc") == nil)
        #expect(PriceParser.parse(",") == nil)
    }

    // MARK: - Regression: das Formularfeld (AddPurchaseView.parsePrice)

    @Test func pastedGermanPrice_notOffByFactor1000() {
        // Vorher: "1.234,56" → 1.234 (Decimal-Präfix-Parsing) — Faktor ~1000 daneben.
        #expect(AddPurchaseView.parsePrice("1.234,56") == Decimal(string: "1234.56"))
    }

    @Test func emptyFieldIsZero() {
        #expect(AddPurchaseView.parsePrice("") == 0)
    }
}
