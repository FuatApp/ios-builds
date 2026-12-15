import Testing
import Foundation
@testable import Fangbuch

// B5: CSV-Export — RFC-4180-Quoting, locale-unabhängige Werte, Chronologie.

private let cal: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return calendar
}()

private func d(_ isoDay: String, hour: Int = 12, minute: Int = 0) -> Date {
    let parts = isoDay.split(separator: "-").compactMap { Int($0) }
    return cal.date(from: DateComponents(year: parts[0], month: parts[1],
                                         day: parts[2], hour: hour, minute: minute))!
}

@Suite("CatchCSV")
struct CatchCSVTests {

    @Test func headerAndChronologicalRows() {
        let catches = [
            CatchInput(speciesName: "Zander", date: d("2026-06-01", hour: 21),
                       waterName: "Kanal", createdAt: d("2026-06-01")),
            CatchInput(speciesName: "Hecht", count: 1, date: d("2026-05-14", hour: 6,
                                                               minute: 30),
                       lengthCm: 84.0, weightGrams: 5_200, bait: "Gummifisch",
                       waterName: "See", createdAt: d("2026-05-14"),
                       weatherRaw: "rain", airTempCelsius: 9, notes: "Am Schilf")
        ]
        let csv = CatchCSV.csv(catches: catches, calendar: cal)
        let lines = csv.components(separatedBy: "\r\n")
        #expect(lines.count == 3)
        #expect(lines[0] == CatchCSV.header)
        // Chronologisch aufsteigend: Hecht (Mai) vor Zander (Juni).
        #expect(lines[1].hasPrefix("2026-05-14,06:30,See,Hecht,1,84.0,5200,Gummifisch,rain,9,"))
        #expect(lines[1].hasSuffix(",Am Schilf"))
        #expect(lines[2].hasPrefix("2026-06-01,21:00,Kanal,Zander,1,,,,,,"))
    }

    @Test func fieldsWithCommaOrQuoteAreEscaped() {
        #expect(CatchCSV.escaped("Wurm, rot") == "\"Wurm, rot\"")
        #expect(CatchCSV.escaped("5\" Shad") == "\"5\"\" Shad\"")
        #expect(CatchCSV.escaped("Zeile\nzwei") == "\"Zeile\nzwei\"")
        #expect(CatchCSV.escaped("simpel") == "simpel")
    }

    @Test func escapedFieldsSurviveInRow() {
        let catches = [
            CatchInput(speciesName: "Hecht", date: d("2026-05-14"),
                       bait: "Wurm, rot", waterName: "See, Ostufer",
                       createdAt: d("2026-05-14"))
        ]
        let csv = CatchCSV.csv(catches: catches, calendar: cal)
        #expect(csv.contains("\"See, Ostufer\""))
        #expect(csv.contains("\"Wurm, rot\""))
    }

    @Test func lengthUsesDotDecimalRegardlessOfLocale() {
        let catches = [
            CatchInput(speciesName: "Barsch", date: d("2026-05-14"),
                       lengthCm: 31.5, createdAt: d("2026-05-14"))
        ]
        let csv = CatchCSV.csv(catches: catches, calendar: cal)
        #expect(csv.contains(",31.5,"))
        #expect(!csv.contains("31,5"))
    }

    @Test func fileNameContainsDate() {
        let name = CatchCSV.fileName(now: d("2026-07-26"), calendar: cal)
        #expect(name == "Fangbuch-Export-2026-07-26.csv")
    }
}
