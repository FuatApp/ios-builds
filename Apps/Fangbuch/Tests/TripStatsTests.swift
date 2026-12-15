import Testing
import Foundation
@testable import Fangbuch

// B1: Erfolgsquote, Schneidertage, Angeltage, Fang↔Trip-Zuordnung — alles pure,
// kein SwiftData-Container nötig. Fixer Kalender, keine exakten Double-Vergleiche.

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

@Suite("TripStatsEngine")
struct TripStatsTests {

    // MARK: - Zuordnung

    @Test func explicitTripIDWinsOverDayMatch() {
        let tripA = TripInput(date: d("2026-05-14", hour: 6), waterName: "See")
        let tripB = TripInput(date: d("2026-05-14", hour: 18), waterName: "See")
        // Fang explizit an Trip B gehängt — zählt NICHT für Trip A.
        let entry = CatchInput(speciesName: "Hecht", count: 2, date: d("2026-05-14", hour: 19),
                               waterName: "See", tripID: tripB.id)
        #expect(!TripStatsEngine.belongs(entry, to: tripA, calendar: cal))
        #expect(TripStatsEngine.belongs(entry, to: tripB, calendar: cal))
        #expect(TripStatsEngine.fishCount(for: tripB, catches: [entry], calendar: cal) == 2)
    }

    @Test func unlinkedCatchMatchesByDayAndWater() {
        let trip = TripInput(date: d("2026-05-14", hour: 6), waterName: "See")
        let sameDaySameWater = CatchInput(speciesName: "Barsch", count: 3,
                                          date: d("2026-05-14", hour: 20), waterName: "See")
        let sameDayOtherWater = CatchInput(speciesName: "Barsch",
                                           date: d("2026-05-14"), waterName: "Kanal")
        let otherDay = CatchInput(speciesName: "Barsch",
                                  date: d("2026-05-15"), waterName: "See")
        #expect(TripStatsEngine.belongs(sameDaySameWater, to: trip, calendar: cal))
        #expect(!TripStatsEngine.belongs(sameDayOtherWater, to: trip, calendar: cal))
        #expect(!TripStatsEngine.belongs(otherDay, to: trip, calendar: cal))
    }

    // MARK: - Kennzahlen

    @Test func statsCountBlanksSuccessRateAndAnglingDays() {
        let trips = [
            TripInput(date: d("2026-05-14", hour: 6), waterName: "See"),      // 2 Fische
            TripInput(date: d("2026-05-14", hour: 18), waterName: "Kanal"),   // Schneidertag
            TripInput(date: d("2026-06-01", hour: 5), waterName: "See"),      // 5 Fische
            TripInput(date: d("2026-06-08", hour: 5), waterName: "See"),      // Schneidertag
            TripInput(date: d("2025-10-01", hour: 7), waterName: "See")       // anderes Jahr
        ]
        let catches = [
            CatchInput(speciesName: "Hecht", count: 2, date: d("2026-05-14", hour: 8),
                       waterName: "See"),
            CatchInput(speciesName: "Rotauge", count: 5, date: d("2026-06-01", hour: 7),
                       waterName: "See")
        ]
        let stats = TripStatsEngine.stats(trips: trips, catches: catches,
                                          year: 2026, calendar: cal)
        #expect(stats.tripCount == 4)
        #expect(stats.blankCount == 2)
        #expect(stats.successRatePercent == 50)
        #expect(stats.fishTotal == 7)
        // 14.05. zählt als EIN Angeltag trotz zweier Trips (See + Kanal am selben Tag).
        #expect(stats.anglingDayCount == 3)
        #expect(stats.perWater == [
            TripWaterDays(name: "See", dayCount: 3),
            TripWaterDays(name: "Kanal", dayCount: 1)
        ])
    }

    @Test func statsWithoutTripsHasNilSuccessRate() {
        let stats = TripStatsEngine.stats(trips: [], catches: [], year: 2026, calendar: cal)
        #expect(stats.tripCount == 0)
        #expect(stats.successRatePercent == nil)
        #expect(stats.anglingDayCount == 0)
    }

    @Test func allYearsIncludesEverything() {
        let trips = [
            TripInput(date: d("2025-10-01"), waterName: "See"),
            TripInput(date: d("2026-05-14"), waterName: "See")
        ]
        let stats = TripStatsEngine.stats(trips: trips, catches: [], year: nil, calendar: cal)
        #expect(stats.tripCount == 2)
        #expect(stats.blankCount == 2)
        #expect(stats.successRatePercent == 0)
    }

    // MARK: - PDF-Kennzahlen (Angeltage inkl. Leermeldung)

    @Test func reportNumbersFilterByYearAndWater() throws {
        let trips = [
            TripInput(date: d("2026-03-01"), waterName: "See"),
            TripInput(date: d("2026-03-02"), waterName: "See"),
            TripInput(date: d("2026-03-03"), waterName: "Kanal"),
            TripInput(date: d("2025-03-01"), waterName: "See")
        ]
        let catches = [
            CatchInput(speciesName: "Hecht", date: d("2026-03-01", hour: 9), waterName: "See")
        ]
        let all = try #require(TripStatsEngine.reportNumbers(
            trips: trips, catches: catches, year: 2026, waterName: nil, calendar: cal))
        #expect(all.anglingDays == 3)
        #expect(all.blankTrips == 2)

        let seeOnly = try #require(TripStatsEngine.reportNumbers(
            trips: trips, catches: catches, year: 2026, waterName: "See", calendar: cal))
        #expect(seeOnly.anglingDays == 2)
        #expect(seeOnly.blankTrips == 1)

        // Keine Trips im Jahr/Filter → nil (keine Angeltage-Zeile im PDF).
        #expect(TripStatsEngine.reportNumbers(trips: trips, catches: catches,
                                              year: 2024, waterName: nil,
                                              calendar: cal) == nil)
    }

    // MARK: - Dauer-Format

    @Test func durationTextFormats() {
        #expect(TripStatsEngine.durationText(minutes: nil) == nil)
        #expect(TripStatsEngine.durationText(minutes: 0) == nil)
        #expect(TripStatsEngine.durationText(minutes: 45) == "45 min")
        #expect(TripStatsEngine.durationText(minutes: 120) == "2 h")
        #expect(TripStatsEngine.durationText(minutes: 150) == "2 h 30 min")
    }
}
