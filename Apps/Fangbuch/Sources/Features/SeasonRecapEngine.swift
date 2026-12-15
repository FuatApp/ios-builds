import Foundation

/// Saison-Rückblick (1.1, Share-Cards): die Kennzahlen EINER Saison (= Kalenderjahr)
/// als teilbares Artefakt. Rein aus `CatchInput`/`TripInput` berechnet — pur + testbar.
struct SeasonRecap: Equatable {
    /// Meistbefischtes Gewässer: eindeutige Kalendertage (Ausflug ODER Fang) je Gewässer.
    struct TopWater: Equatable {
        let name: String
        let dayCount: Int
    }

    let year: Int
    /// Anzahl Fang-Einträge im Jahr.
    let entryCount: Int
    /// Σ `count` (Anzahl Fische) im Jahr.
    let fishTotal: Int
    /// Größter Fang (§5.3: max Gewicht; ohne Gewichte max Länge; sonst nil).
    let biggest: BiggestCatch?
    /// Meistbefischtes Gewässer; nil ohne Gewässer-Zuordnung.
    let topWater: TopWater?
    /// Eindeutige Kalendertage mit Ausflug ODER Fang — der Rückblick zählt auch
    /// Angeltage von Nutzern, die nie Trips erfassen (anders als die Trip-Statistik).
    let anglingDayCount: Int
    /// Erfolgsquote aus `TripStatsEngine` (nur Ausflüge können Schneidertage haben);
    /// nil ohne Ausflüge im Jahr.
    let successRatePercent: Int?

    /// Karte lohnt sich erst, wenn es überhaupt etwas zu zeigen gibt.
    var hasContent: Bool { entryCount > 0 || anglingDayCount > 0 }
}

/// Reine, zustandslose Saison-Aggregation (1.1). Datumsarithmetik ausschließlich
/// über den injizierten `Calendar` (Tests: Europe/Berlin).
enum SeasonRecapEngine {

    static func recap(catches: [CatchInput], trips: [TripInput], year: Int,
                      calendar: Calendar = .current) -> SeasonRecap {
        let catchStats = StatsEngine.stats(catches: catches, year: year, calendar: calendar)
        let tripStats = TripStatsEngine.stats(trips: trips, catches: catches,
                                              year: year, calendar: calendar)
        let yearCatches = StatsEngine.filter(catches: catches, year: year, calendar: calendar)
        let yearTrips = trips.filter { calendar.component(.year, from: $0.date) == year }

        // ----- Angeltage: eindeutige Kalendertage mit Ausflug ODER Fang -----
        var days = Set(yearTrips.map { calendar.startOfDay(for: $0.date) })
        for entry in yearCatches {
            days.insert(calendar.startOfDay(for: entry.date))
        }

        // ----- Top-Gewässer: eindeutige Tage je Gewässername (Trips + Fänge) -----
        var daysPerWater: [String: Set<Date>] = [:]
        for trip in yearTrips {
            guard let name = trip.waterName, !name.isEmpty else { continue }
            daysPerWater[name, default: []].insert(calendar.startOfDay(for: trip.date))
        }
        for entry in yearCatches {
            guard let name = entry.waterName, !name.isEmpty else { continue }
            daysPerWater[name, default: []].insert(calendar.startOfDay(for: entry.date))
        }
        let top = daysPerWater
            .map { (name: $0.key, dayCount: $0.value.count) }
            .sorted {
                if $0.dayCount != $1.dayCount { return $0.dayCount > $1.dayCount }
                return $0.name < $1.name
            }
            .first

        return SeasonRecap(year: year,
                           entryCount: catchStats.entryCount,
                           fishTotal: catchStats.fishCount,
                           biggest: catchStats.biggest,
                           topWater: top.map {
                               SeasonRecap.TopWater(name: $0.name, dayCount: $0.dayCount)
                           },
                           anglingDayCount: days.count,
                           successRatePercent: tripStats.successRatePercent)
    }
}
