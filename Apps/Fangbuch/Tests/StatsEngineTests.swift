import Testing
import Foundation
@testable import Fangbuch

// Pflicht-Testfälle aus §13.1 des Build-Prompts. Alle Funktionen sind pure —
// kein SwiftData-Container nötig. Fixer Kalender (gregorianisch, Europe/Berlin),
// keine exakten Double-`==`-Vergleiche (Toleranz, Konventions-Nachtrag).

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

/// Fixture „Saison 2026" (§13.1) + 1 Fang „Karpfen×1 24.12.2025".
/// `hechtVariant`: dritter Hecht als „hecht " (Normalisierungs-Test, Fall 7).
private func season2026(hechtVariant: Bool = false) -> [CatchInput] {
    let base = d("2026-01-01")
    func created(_ index: Int) -> Date { base.addingTimeInterval(Double(index) * 60) }
    return [
        CatchInput(speciesName: "Hecht", count: 1, date: d("2026-05-14"),
                   waterName: "Vereinssee Erft", createdAt: created(0)),
        CatchInput(speciesName: "Hecht", count: 1, date: d("2026-05-20"),
                   lengthCm: 78.0, weightGrams: 4_500, bait: "Gummifisch",
                   waterName: "Vereinssee Erft", createdAt: created(1)),
        CatchInput(speciesName: hechtVariant ? "hecht " : "Hecht", count: 1,
                   date: d("2026-10-03"),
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

@Suite("StatsEngine")
struct StatsEngineTests {

    // MARK: - Fall 1: Jahres-Filter + Summen

    @Test func statsFor2026CountsEntriesAndFish() {
        let stats = StatsEngine.stats(catches: season2026(), year: 2026, calendar: cal)
        #expect(stats.entryCount == 6)
        #expect(stats.fishCount == 11)   // 1+1+1+2+5+1 — 2025er Karpfen ausgeschlossen
        #expect(!stats.speciesCounts.contains { $0.name == "Karpfen" })
    }

    // MARK: - Fall 2: Arten-Reihenfolge

    @Test func speciesCountsOrderedByFishCountThenName() {
        let stats = StatsEngine.stats(catches: season2026(), year: 2026, calendar: cal)
        #expect(stats.speciesCounts == [
            NameCount(name: "Rotauge", fishCount: 5),
            NameCount(name: "Hecht", fishCount: 3),
            NameCount(name: "Barsch", fishCount: 2),
            NameCount(name: "Zander", fishCount: 1)
        ])
    }

    // MARK: - Fall 3: Monate + bester Monat (Gleichstand → früherer)

    @Test func monthCountsAndBestMonth() {
        let stats = StatsEngine.stats(catches: season2026(), year: 2026, calendar: cal)
        #expect(stats.monthCounts[4] == 5)   // Mai
        #expect(stats.monthCounts[5] == 5)   // Juni
        #expect(stats.monthCounts[9] == 1)   // Oktober
        #expect(StatsEngine.bestMonth(monthCounts: stats.monthCounts) == 4)
    }

    @Test func bestMonthAllZeroIsNil() {
        #expect(StatsEngine.bestMonth(monthCounts: [Int](repeating: 0, count: 12)) == nil)
    }

    // MARK: - Fall 4: Köder-Ranking

    @Test func baitRankingIgnoresCatchesWithoutBait() {
        let stats = StatsEngine.stats(catches: season2026(), year: 2026, calendar: cal)
        #expect(stats.baitRanking == [
            NameCount(name: "Wurm", fishCount: 7),
            NameCount(name: "Gummifisch", fishCount: 2)
        ])
    }

    // MARK: - Fall 5: größter Fang

    @Test func biggestIsHeaviestCatch() throws {
        let stats = StatsEngine.stats(catches: season2026(), year: 2026, calendar: cal)
        let biggest = try #require(stats.biggest)
        #expect(biggest.speciesName == "Hecht")
        #expect(biggest.weightGrams == 4_500)
    }

    @Test func biggestFallsBackToLongestWithoutAnyWeight() throws {
        let catches = [
            CatchInput(speciesName: "Barsch", date: d("2026-04-01"), lengthCm: 28.0,
                       createdAt: d("2026-04-01")),
            CatchInput(speciesName: "Hecht", date: d("2026-04-02"), lengthCm: 92.5,
                       createdAt: d("2026-04-02")),
            CatchInput(speciesName: "Rotauge", date: d("2026-04-03"),
                       createdAt: d("2026-04-03"))
        ]
        let stats = StatsEngine.stats(catches: catches, year: 2026, calendar: cal)
        let biggest = try #require(stats.biggest)
        #expect(biggest.speciesName == "Hecht")
        #expect(abs((biggest.lengthCm ?? 0) - 92.5) < 0.001)
    }

    @Test func biggestIsNilWithoutWeightAndLength() {
        let catches = [
            CatchInput(speciesName: "Rotauge", count: 3, date: d("2026-04-03"),
                       createdAt: d("2026-04-03"))
        ]
        let stats = StatsEngine.stats(catches: catches, year: 2026, calendar: cal)
        #expect(stats.biggest == nil)
    }

    // MARK: - Fall 6: alle Jahre (Pro)

    @Test func statsAllYearsIncludesKarpfen() {
        let stats = StatsEngine.stats(catches: season2026(), year: nil, calendar: cal)
        #expect(stats.entryCount == 7)
        #expect(stats.speciesCounts.contains(NameCount(name: "Karpfen", fishCount: 1)))
    }

    // MARK: - Fall 7: Arten-Normalisierung

    @Test func speciesNamesAggregateCaseInsensitiveTrimmed() {
        // „hecht " und „Hecht" ⇒ EINE Art; Anzeige = zuerst erfasste Schreibweise.
        let stats = StatsEngine.stats(catches: season2026(hechtVariant: true),
                                      year: 2026, calendar: cal)
        #expect(stats.speciesCounts.contains(NameCount(name: "Hecht", fishCount: 3)))
        #expect(!stats.speciesCounts.contains { $0.name == "hecht" })
    }

    // MARK: - Fall 12: DST-Grenze (29.03.2026)

    @Test func dstBoundaryKeepsMonthStable() {
        let catches = [
            CatchInput(speciesName: "Forelle", count: 2, date: d("2026-03-29", hour: 3),
                       createdAt: d("2026-03-29", hour: 3))
        ]
        let stats = StatsEngine.stats(catches: catches, year: 2026, calendar: cal)
        #expect(stats.monthCounts[2] == 2)   // März — keine 86 400-Sekunden-Arithmetik
        #expect(stats.monthCounts[3] == 0)
    }
}

// MARK: - Fall 8: Free-Limit

@Suite("FreeLimit")
struct FreeLimitTests {

    @Test func fifteenEntriesReachTheGate() {
        let catches = (1...15).map { day in
            CatchInput(speciesName: "Rotauge", count: 1, date: d("2026-04-\(day)"),
                       createdAt: d("2026-04-\(day)"))
        }
        #expect(FreeLimit.entriesInYear(catches: catches, year: 2026, calendar: cal) == 15)
        #expect(FreeLimit.blocksNewEntry(on: d("2026-07-01"), existing: catches,
                                         calendar: cal))
        // 14 Einträge blocken noch nicht.
        #expect(!FreeLimit.blocksNewEntry(on: d("2026-07-01"),
                                          existing: Array(catches.prefix(14)),
                                          calendar: cal))
    }

    @Test func yearBoundaryCountsSeparately() {
        let catches = [
            CatchInput(speciesName: "Hecht", date: d("2026-12-31"),
                       createdAt: d("2026-12-31")),
            CatchInput(speciesName: "Hecht", date: d("2027-01-01"),
                       createdAt: d("2027-01-01"))
        ]
        #expect(FreeLimit.entriesInYear(catches: catches, year: 2026, calendar: cal) == 1)
        #expect(FreeLimit.entriesInYear(catches: catches, year: 2027, calendar: cal) == 1)
    }

    @Test func countNinetyNineIsStillOneEntry() {
        let catches = [
            CatchInput(speciesName: "Rotauge", count: 99, date: d("2026-06-01"),
                       createdAt: d("2026-06-01"))
        ]
        #expect(FreeLimit.entriesInYear(catches: catches, year: 2026, calendar: cal) == 1)
    }
}

// MARK: - Fall 9: Formatter

@Suite("CatchFormatters")
struct CatchFormattersTests {

    private let german = Locale(identifier: "de_DE")
    private let english = Locale(identifier: "en_US")

    @Test func weightBelowOneKilogramStaysInGrams() {
        #expect(CatchFormatters.weightText(grams: 850, locale: german) == "850 g")
        #expect(CatchFormatters.weightText(grams: 850, locale: english) == "850 g")
    }

    @Test func weightInKilogramsUsesLocaleSeparator() {
        #expect(CatchFormatters.weightText(grams: 2_450, locale: german) == "2,45 kg")
        #expect(CatchFormatters.weightText(grams: 2_450, locale: english) == "2.45 kg")
    }

    @Test func kilogramInputAcceptsCommaAndDot() {
        #expect(CatchFormatters.gramsFromKilogramInput("2,45") == 2_450)
        #expect(CatchFormatters.gramsFromKilogramInput("2.45") == 2_450)
    }

    @Test func lengthParsingNormalizesComma() throws {
        let value = try #require(CatchFormatters.parseLengthCm("45,5"))
        #expect(abs(value - 45.5) < 0.001)
        #expect(CatchFormatters.lengthText(cm: 45.5, locale: german) == "45,5 cm")
    }

    @Test func outOfRangeValuesAreRejected() {
        #expect(CatchFormatters.parseLengthCm("0,5") == nil)
        #expect(CatchFormatters.parseLengthCm("400") == nil)
        #expect(CatchFormatters.gramsFromGramInput("0") == nil)
        #expect(CatchFormatters.gramsFromKilogramInput("250") == nil)  // > 200 kg
    }
}
