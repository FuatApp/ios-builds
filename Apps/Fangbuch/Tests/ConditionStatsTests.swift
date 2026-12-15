import Testing
import Foundation
@testable import Fangbuch

// B4: Mondphase (Anker = echte Finsternisse) + Bedingungs-Muster — alles pure.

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

@Suite("MoonPhase")
struct MoonPhaseTests {

    /// UTC-Datum für astronomische Anker (Finsternisse sind exakte Neu-/Vollmonde).
    private func utc(_ year: Int, _ month: Int, _ day: Int,
                     _ hour: Int, _ minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar.date(from: DateComponents(year: year, month: month, day: day,
                                                  hour: hour, minute: minute))!
    }

    @Test func referenceEpochIsNewMoon() {
        #expect(MoonPhase.phase(for: utc(2000, 1, 6, 18, 14)) == .newMoon)
    }

    @Test func solarEclipse2024IsNewMoon() {
        // Totale Sonnenfinsternis 08.04.2024 18:21 UTC ⇒ exakter Neumond.
        #expect(MoonPhase.phase(for: utc(2024, 4, 8, 18, 21)) == .newMoon)
    }

    @Test func lunarEclipse2015IsFullMoon() {
        // Totale Mondfinsternis 28.09.2015 02:47 UTC ⇒ exakter Vollmond.
        #expect(MoonPhase.phase(for: utc(2015, 9, 28, 2, 47)) == .fullMoon)
    }

    @Test func quartersFollowFromSyntheticOffsets() {
        // Referenz + ¼/½/¾ synodischer Monat ⇒ erstes Viertel / Vollmond / letztes Viertel.
        let reference = utc(2000, 1, 6, 18, 14)
        let synodic = 29.530_588_67 * 86_400.0
        #expect(MoonPhase.phase(for: reference.addingTimeInterval(synodic * 0.25)) == .firstQuarter)
        #expect(MoonPhase.phase(for: reference.addingTimeInterval(synodic * 0.5)) == .fullMoon)
        #expect(MoonPhase.phase(for: reference.addingTimeInterval(synodic * 0.75)) == .lastQuarter)
    }

    @Test func datesBeforeReferenceEpochWork() {
        // 1 synodischer Monat VOR der Referenz ist ebenfalls Neumond (negatives Modulo!).
        let reference = utc(2000, 1, 6, 18, 14)
        let synodic = 29.530_588_67 * 86_400.0
        #expect(MoonPhase.phase(for: reference.addingTimeInterval(-synodic)) == .newMoon)
        #expect(MoonPhase.phase(for: reference.addingTimeInterval(-synodic * 0.5)) == .fullMoon)
    }
}

@Suite("ConditionStatsEngine")
struct ConditionStatsTests {

    @Test func hourBucketsSumCounts() {
        let catches = [
            CatchInput(speciesName: "Hecht", count: 1, date: d("2026-05-14", hour: 6)),
            CatchInput(speciesName: "Barsch", count: 3, date: d("2026-05-15", hour: 7)),
            CatchInput(speciesName: "Zander", count: 1, date: d("2026-05-16", hour: 21)),
            CatchInput(speciesName: "Rotauge", count: 2, date: d("2026-05-17", hour: 0))
        ]
        let stats = ConditionStatsEngine.stats(catches: catches, year: 2026, calendar: cal)
        #expect(stats.hourBuckets.count == 8)
        #expect(stats.hourBuckets[2] == 4)   // 6–9 Uhr: 1 + 3
        #expect(stats.hourBuckets[7] == 1)   // 21–24 Uhr
        #expect(stats.hourBuckets[0] == 2)   // 0–3 Uhr
        #expect(ConditionStatsEngine.bestHourBucket(stats.hourBuckets) == 2)
        #expect(ConditionStatsEngine.hourBucketLabel(2) == "6–9")
    }

    @Test func bestHourBucketAllZeroIsNil() {
        #expect(ConditionStatsEngine.bestHourBucket([Int](repeating: 0, count: 8)) == nil)
    }

    @Test func weatherCountsIgnoreCatchesWithoutWeather() {
        let catches = [
            CatchInput(speciesName: "Hecht", count: 2, date: d("2026-05-14"),
                       weatherRaw: WeatherCondition.rain.rawValue),
            CatchInput(speciesName: "Barsch", count: 1, date: d("2026-05-15"),
                       weatherRaw: WeatherCondition.rain.rawValue),
            CatchInput(speciesName: "Zander", count: 1, date: d("2026-05-16"))   // ohne Wetter
        ]
        let stats = ConditionStatsEngine.stats(catches: catches, year: 2026, calendar: cal)
        #expect(stats.weatherCounts.count == 1)
        #expect(stats.weatherCounts[0].condition == .rain)
        #expect(stats.weatherCounts[0].fishCount == 3)
    }

    @Test func moonCountsAlwaysComputable() {
        let catches = [
            CatchInput(speciesName: "Hecht", count: 2, date: d("2026-05-14"))
        ]
        let stats = ConditionStatsEngine.stats(catches: catches, year: 2026, calendar: cal)
        #expect(stats.moonCounts.reduce(0) { $0 + $1.fishCount } == 2)
    }

    @Test func baitBySpeciesPicksTopBaitPerSpecies() {
        let catches = [
            CatchInput(speciesName: "Hecht", count: 3, date: d("2026-05-14"),
                       bait: "Gummifisch", createdAt: d("2026-05-14")),
            CatchInput(speciesName: "Hecht", count: 1, date: d("2026-05-15"),
                       bait: "Wobbler", createdAt: d("2026-05-15")),
            CatchInput(speciesName: "Barsch", count: 2, date: d("2026-05-16"),
                       bait: "Wurm", createdAt: d("2026-05-16")),
            CatchInput(speciesName: "Rotauge", count: 9, date: d("2026-05-17"),
                       createdAt: d("2026-05-17"))   // ohne Köder → keine Zeile
        ]
        let stats = ConditionStatsEngine.stats(catches: catches, year: 2026, calendar: cal)
        #expect(stats.baitBySpecies == [
            ConditionStatsEngine.SpeciesBait(speciesName: "Hecht",
                                             baitName: "Gummifisch", fishCount: 3),
            ConditionStatsEngine.SpeciesBait(speciesName: "Barsch",
                                             baitName: "Wurm", fishCount: 2)
        ])
    }

    @Test func yearFilterExcludesOtherYears() {
        let catches = [
            CatchInput(speciesName: "Hecht", count: 1, date: d("2025-05-14", hour: 6)),
            CatchInput(speciesName: "Hecht", count: 1, date: d("2026-05-14", hour: 6))
        ]
        let stats = ConditionStatsEngine.stats(catches: catches, year: 2026, calendar: cal)
        #expect(stats.hourBuckets.reduce(0, +) == 1)
        let all = ConditionStatsEngine.stats(catches: catches, year: nil, calendar: cal)
        #expect(all.hourBuckets.reduce(0, +) == 2)
    }
}
