import Testing
import Foundation
@testable import Fangbuch

// 1.1 Share-Cards: Saison-Rückblick — pure Aggregation, kein SwiftData-Container.
// Fixer Kalender Europe/Berlin, keine exakten Double-Vergleiche.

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

@Suite("SeasonRecapEngine")
struct SeasonRecapTests {

    @Test func recapAggregatesSeasonNumbers() {
        let trips = [
            TripInput(date: d("2026-05-14", hour: 6), waterName: "See"),   // 2 Hechte
            TripInput(date: d("2026-05-20", hour: 6), waterName: "See"),   // Schneidertag
            TripInput(date: d("2026-06-01", hour: 5), waterName: "Kanal"), // 5 Rotaugen
            TripInput(date: d("2025-10-01", hour: 7), waterName: "See")    // anderes Jahr
        ]
        let catches = [
            CatchInput(speciesName: "Hecht", count: 2, date: d("2026-05-14", hour: 8),
                       lengthCm: 92, weightGrams: 7400, waterName: "See"),
            CatchInput(speciesName: "Rotauge", count: 5, date: d("2026-06-01", hour: 7),
                       waterName: "Kanal"),
            // Fang OHNE Trip an einem eigenen Tag — zählt trotzdem als Angeltag.
            CatchInput(speciesName: "Barsch", count: 1, date: d("2026-07-03", hour: 19),
                       lengthCm: 35, waterName: "See"),
            // Anderes Jahr — raus.
            CatchInput(speciesName: "Wels", count: 1, date: d("2025-08-01", hour: 22),
                       weightGrams: 20_000, waterName: "See")
        ]
        let recap = SeasonRecapEngine.recap(catches: catches, trips: trips,
                                            year: 2026, calendar: cal)
        #expect(recap.year == 2026)
        #expect(recap.entryCount == 3)
        #expect(recap.fishTotal == 8)
        // Größter Fang: max Gewicht — der 2025er-Wels zählt nicht.
        #expect(recap.biggest == BiggestCatch(speciesName: "Hecht",
                                              lengthCm: 92, weightGrams: 7400))
        // See: 14.05. (Trip+Fang = 1 Tag), 20.05., 03.07. = 3 Tage; Kanal: 1 Tag.
        #expect(recap.topWater == SeasonRecap.TopWater(name: "See", dayCount: 3))
        // Angeltage gesamt: 14.05., 20.05., 01.06., 03.07. = 4 (Trip+Fang am
        // selben Tag zählt EINMAL).
        #expect(recap.anglingDayCount == 4)
        // 3 Trips 2026, davon 1 Schneidertag → 67 %.
        #expect(recap.successRatePercent == 67)
        #expect(recap.hasContent)
    }

    @Test func recapWithoutTripsUsesCatchDays() {
        let catches = [
            CatchInput(speciesName: "Barsch", count: 2, date: d("2026-04-01", hour: 7),
                       lengthCm: 30, waterName: "See"),
            CatchInput(speciesName: "Barsch", count: 1, date: d("2026-04-01", hour: 19),
                       waterName: "See"),
            CatchInput(speciesName: "Hecht", count: 1, date: d("2026-04-09", hour: 6),
                       lengthCm: 74, waterName: "See")
        ]
        let recap = SeasonRecapEngine.recap(catches: catches, trips: [],
                                            year: 2026, calendar: cal)
        #expect(recap.anglingDayCount == 2)
        // Ohne Ausflüge keine Erfolgsquote (kein Schneidertag-Begriff).
        #expect(recap.successRatePercent == nil)
        #expect(recap.topWater == SeasonRecap.TopWater(name: "See", dayCount: 2))
        // Kein Gewicht erfasst → größter Fang nach Länge.
        #expect(recap.biggest == BiggestCatch(speciesName: "Hecht",
                                              lengthCm: 74, weightGrams: nil))
    }

    @Test func emptySeasonHasNoContent() {
        let recap = SeasonRecapEngine.recap(catches: [], trips: [],
                                            year: 2026, calendar: cal)
        #expect(recap.entryCount == 0)
        #expect(recap.fishTotal == 0)
        #expect(recap.biggest == nil)
        #expect(recap.topWater == nil)
        #expect(recap.anglingDayCount == 0)
        #expect(recap.successRatePercent == nil)
        #expect(!recap.hasContent)
    }

    @Test func blankSeasonWithTripsOnlyHasContent() {
        // Nur Schneidertage — die Karte darf trotzdem erzählt werden (0 % Quote).
        let trips = [
            TripInput(date: d("2026-03-01"), waterName: "See"),
            TripInput(date: d("2026-03-08"), waterName: "See")
        ]
        let recap = SeasonRecapEngine.recap(catches: [], trips: trips,
                                            year: 2026, calendar: cal)
        #expect(recap.hasContent)
        #expect(recap.fishTotal == 0)
        #expect(recap.anglingDayCount == 2)
        #expect(recap.successRatePercent == 0)
    }

    @Test func topWaterTieBreaksByName() {
        let trips = [
            TripInput(date: d("2026-05-01"), waterName: "Zander-Kanal"),
            TripInput(date: d("2026-05-02"), waterName: "Aasee")
        ]
        let recap = SeasonRecapEngine.recap(catches: [], trips: trips,
                                            year: 2026, calendar: cal)
        #expect(recap.topWater == SeasonRecap.TopWater(name: "Aasee", dayCount: 1))
    }

    @Test func recapFiltersStrictlyByYear() {
        let catches = [
            CatchInput(speciesName: "Hecht", count: 1, date: d("2025-12-31", hour: 23),
                       waterName: "See"),
            CatchInput(speciesName: "Hecht", count: 1, date: d("2026-01-01", hour: 1),
                       waterName: "See")
        ]
        let recap = SeasonRecapEngine.recap(catches: catches, trips: [],
                                            year: 2026, calendar: cal)
        #expect(recap.fishTotal == 1)
        #expect(recap.anglingDayCount == 1)
    }
}
