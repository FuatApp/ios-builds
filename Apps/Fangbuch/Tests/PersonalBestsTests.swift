import Testing
import Foundation
@testable import Fangbuch

// B2: PB-Ermittlung — pure, keine exakten Double-`==`-Vergleiche (Toleranz).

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

@Suite("PersonalBests")
struct PersonalBestsTests {

    @Test func longestAndHeaviestPerSpecies() throws {
        let catches = [
            CatchInput(speciesName: "Hecht", date: d("2026-05-01"),
                       lengthCm: 66.0, weightGrams: 2_700, createdAt: d("2026-05-01")),
            CatchInput(speciesName: "Hecht", date: d("2026-06-01"),
                       lengthCm: 84.0, weightGrams: 5_200, createdAt: d("2026-06-01")),
            CatchInput(speciesName: "Barsch", date: d("2026-05-02"),
                       lengthCm: 31.0, createdAt: d("2026-05-02")),
            CatchInput(speciesName: "Rotauge", count: 5, date: d("2026-05-03"),
                       createdAt: d("2026-05-03"))   // ohne Maße → kein PB-Eintrag
        ]
        let bests = PersonalBests.bests(catches: catches)
        #expect(bests.count == 2)
        // Sortierung: bestes Gewicht zuerst.
        #expect(bests[0].speciesName == "Hecht")
        #expect(bests[0].bestWeightGrams == 5_200)
        #expect(abs((bests[0].bestLengthCm ?? 0) - 84.0) < 0.001)
        #expect(bests[1].speciesName == "Barsch")
        #expect(bests[1].bestWeightGrams == nil)
        #expect(abs((bests[1].bestLengthCm ?? 0) - 31.0) < 0.001)
    }

    @Test func lengthAndWeightRecordsCanBeDifferentCatches() {
        // Langer schlanker Fisch vs. kurzer schwerer Fisch — beide halten je einen Rekord.
        let long = CatchInput(speciesName: "Karpfen", date: d("2026-04-01"),
                              lengthCm: 80.0, weightGrams: 6_000, createdAt: d("2026-04-01"))
        let heavy = CatchInput(speciesName: "Karpfen", date: d("2026-05-01"),
                               lengthCm: 72.0, weightGrams: 9_500, createdAt: d("2026-05-01"))
        let bests = PersonalBests.bests(catches: [long, heavy])
        #expect(bests.count == 1)
        #expect(abs((bests[0].bestLengthCm ?? 0) - 80.0) < 0.001)
        #expect(bests[0].bestWeightGrams == 9_500)

        let ids = PersonalBests.recordIDs(catches: [long, heavy])
        #expect(ids.contains(long.id))
        #expect(ids.contains(heavy.id))
    }

    @Test func tieGoesToEarlierCatch() {
        let first = CatchInput(speciesName: "Zander", date: d("2026-03-01"),
                               lengthCm: 60.0, createdAt: d("2026-03-01"))
        let later = CatchInput(speciesName: "Zander", date: d("2026-08-01"),
                               lengthCm: 60.0, createdAt: d("2026-08-01"))
        let ids = PersonalBests.recordIDs(catches: [later, first])
        #expect(ids.contains(first.id))
        #expect(!ids.contains(later.id))
    }

    @Test func speciesNormalizationAggregatesCaseInsensitive() {
        let catches = [
            CatchInput(speciesName: "Hecht", date: d("2026-05-01"),
                       lengthCm: 70.0, createdAt: d("2026-05-01")),
            CatchInput(speciesName: "hecht ", date: d("2026-06-01"),
                       lengthCm: 85.0, createdAt: d("2026-06-01"))
        ]
        let bests = PersonalBests.bests(catches: catches)
        #expect(bests.count == 1)
        #expect(bests[0].speciesName == "Hecht")   // zuerst erfasste Schreibweise
        #expect(abs((bests[0].bestLengthCm ?? 0) - 85.0) < 0.001)
    }

    @Test func noMeasurementsMeansNoRecords() {
        let catches = [
            CatchInput(speciesName: "Rotauge", count: 10, date: d("2026-05-01"),
                       createdAt: d("2026-05-01"))
        ]
        #expect(PersonalBests.bests(catches: catches).isEmpty)
        #expect(PersonalBests.recordIDs(catches: catches).isEmpty)
    }
}
