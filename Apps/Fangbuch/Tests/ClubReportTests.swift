import Testing
import Foundation
@testable import Fangbuch

// Pflicht-Testfälle §13.1 (Fälle 10 + 11): PDF-Zeilen + Pagination. `buildRows` und
// `pageCount` sind pure functions — kein Rendering, kein SwiftData nötig.
// Datums-Assertions über `row.date` (locale-unabhängig), nie über formatierte Strings.

private let cal: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return calendar
}()

private func d(_ isoDay: String, hour: Int = 12) -> Date {
    let parts = isoDay.split(separator: "-").compactMap { Int($0) }
    return cal.date(from: DateComponents(year: parts[0], month: parts[1],
                                         day: parts[2], hour: hour))!
}

/// Fixture „Saison 2026" (§13.1) inkl. Gewässer-Zuordnung + Karpfen 2025.
private func season2026() -> [CatchInput] {
    let base = d("2026-01-01")
    func created(_ index: Int) -> Date { base.addingTimeInterval(Double(index) * 60) }
    return [
        CatchInput(speciesName: "Hecht", count: 1, date: d("2026-05-14"),
                   waterName: "Vereinssee Erft", createdAt: created(0)),
        CatchInput(speciesName: "Hecht", count: 1, date: d("2026-05-20"),
                   lengthCm: 78.0, weightGrams: 4_500, bait: "Gummifisch",
                   waterName: "Vereinssee Erft", createdAt: created(1)),
        CatchInput(speciesName: "Hecht", count: 1, date: d("2026-10-03"),
                   waterName: "Vereinssee Erft", createdAt: created(2)),
        CatchInput(speciesName: "Barsch", count: 2, date: d("2026-05-14"),
                   bait: "Wurm", waterName: "Kanal Nord", createdAt: created(3)),
        CatchInput(speciesName: "Rotauge", count: 5, date: d("2026-06-01"),
                   bait: "Wurm", waterName: "Kanal Nord", createdAt: created(4)),
        CatchInput(speciesName: "Zander", count: 1, date: d("2026-05-20"),
                   weightGrams: 2_100, bait: "Gummifisch",
                   waterName: "Vereinssee Erft", createdAt: created(5)),
        CatchInput(speciesName: "Karpfen", count: 1, date: d("2025-12-24"),
                   waterName: "Vereinssee Erft", createdAt: created(6))
    ]
}

@Suite("ClubReportPDF")
struct ClubReportTests {

    private let german = Locale(identifier: "de_DE")

    // MARK: - Fall 10: Zeilen chronologisch aufsteigend, Tie-Break createdAt

    @Test func buildRows2026WithoutFilterHasSixChronologicalRows() {
        let rows = ClubReportPDF.buildRows(catches: season2026(), year: 2026,
                                           waterName: nil, calendar: cal, locale: german)
        #expect(rows.count == 6)
        // Erste Zeile 14.05.; Tie-Break createdAt: Hecht (created 0) vor Barsch (created 3).
        #expect(cal.isDate(rows[0].date, inSameDayAs: d("2026-05-14")))
        #expect(rows[0].speciesText == "Hecht")
        #expect(rows[1].speciesText == "Barsch")
        // Chronologisch aufsteigend bis 03.10.
        for index in 1..<rows.count {
            #expect(rows[index - 1].date <= rows[index].date)
        }
        #expect(cal.isDate(rows[5].date, inSameDayAs: d("2026-10-03")))
        // 2025er Karpfen ist ausgeschlossen.
        #expect(!rows.contains { $0.speciesText == "Karpfen" })
    }

    @Test func waterFilterReducesRows() {
        let rows = ClubReportPDF.buildRows(catches: season2026(), year: 2026,
                                           waterName: "Kanal Nord",
                                           calendar: cal, locale: german)
        #expect(rows.count == 2)
        #expect(rows.allSatisfy { $0.waterText == "Kanal Nord" })
        #expect(rows[0].speciesText == "Barsch")
        #expect(rows[1].speciesText == "Rotauge")
    }

    @Test func missingMeasurementsRenderAsDash() {
        let rows = ClubReportPDF.buildRows(catches: season2026(), year: 2026,
                                           waterName: nil, calendar: cal, locale: german)
        // Erste Zeile (Hecht 14.05.) hat weder Länge noch Gewicht.
        #expect(rows[0].lengthText == "–")
        #expect(rows[0].weightText == "–")
        // Zeile mit Maßen formatiert nach §5.5.
        #expect(rows[2].lengthText == "78,0 cm")
        #expect(rows[2].weightText == "4,5 kg")
    }

    @Test func countColumnUsesEntryCount() {
        let rows = ClubReportPDF.buildRows(catches: season2026(), year: 2026,
                                           waterName: nil, calendar: cal, locale: german)
        #expect(rows[1].countText == "2")     // Barsch ×2
        #expect(rows.reduce(0) { $0 + $1.count } == 11)
    }

    // MARK: - Fall 11: Pagination (rowsPerPage = 32, fix)

    @Test(arguments: [
        (rows: 0, pages: 1),
        (rows: 1, pages: 1),
        (rows: 32, pages: 1),
        (rows: 33, pages: 2),
        (rows: 64, pages: 2),
        (rows: 96, pages: 3)
    ])
    func pageCountTable(testCase: (rows: Int, pages: Int)) {
        #expect(ClubReportPDF.pageCount(rows: testCase.rows) == testCase.pages)
        #expect(ClubReportPDF.rowsPerPage == 32)
    }
}
