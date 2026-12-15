import Foundation

/// Leichtgewichtiger, SwiftData-freier Eingabewert für Trip-Auswertungen (B1).
struct TripInput {
    let id: UUID
    let date: Date
    let waterName: String?
    let durationMinutes: Int?
    let createdAt: Date

    init(id: UUID = UUID(),
         date: Date,
         waterName: String? = nil,
         durationMinutes: Int? = nil,
         createdAt: Date = .now) {
        self.id = id
        self.date = date
        self.waterName = waterName
        self.durationMinutes = durationMinutes
        self.createdAt = createdAt
    }
}

extension Trip {
    /// Abbildung des SwiftData-Modells auf den puren Eingabewert.
    var statsInput: TripInput {
        TripInput(id: id, date: date, waterName: water?.name,
                  durationMinutes: durationMinutes, createdAt: createdAt)
    }
}

/// Angeltage je Gewässer (eindeutige Kalendertage mit Ausflug).
struct TripWaterDays: Equatable {
    let name: String
    let dayCount: Int
}

/// Kennzahlen der Ausflüge (B1).
struct TripStats: Equatable {
    /// Anzahl Ausflüge im Zeitraum.
    let tripCount: Int
    /// Ausflüge ohne einen einzigen Fisch — Schneidertage.
    let blankCount: Int
    /// Ganzzahlig gerundeter Prozentsatz erfolgreicher Ausflüge; nil ohne Ausflüge.
    let successRatePercent: Int?
    /// Σ Fische, die Ausflügen zugeordnet sind.
    let fishTotal: Int
    /// Eindeutige Kalendertage mit mindestens einem Ausflug (Vereins-„Angeltage").
    let anglingDayCount: Int
    /// Angeltage je Gewässer, absteigend nach Tagen, dann Name aufsteigend.
    let perWater: [TripWaterDays]
}

/// Reine, zustandslose Ausflug-Statistik (B1). Fang↔Trip-Zuordnung:
/// explizite `tripID` gewinnt; ohne Link zählt ein Fang zum Ausflug mit gleichem
/// Kalendertag UND gleichem Gewässer (robust für Fänge, die vor dem Trip erfasst wurden).
enum TripStatsEngine {

    /// Σ Fische (`count`) eines Ausflugs — explizit verknüpfte plus Tag/Gewässer-Treffer.
    static func fishCount(for trip: TripInput, catches: [CatchInput],
                          calendar: Calendar = .current) -> Int {
        catches.reduce(0) { total, entry in
            total + (belongs(entry, to: trip, calendar: calendar) ? entry.count : 0)
        }
    }

    /// Aggregiert alle Trip-Kennzahlen. `year == nil` = alle Jahre (Pro).
    static func stats(trips: [TripInput], catches: [CatchInput], year: Int?,
                      calendar: Calendar = .current) -> TripStats {
        let filtered: [TripInput]
        if let year {
            filtered = trips.filter { calendar.component(.year, from: $0.date) == year }
        } else {
            filtered = trips
        }

        var blank = 0
        var fishTotal = 0
        for trip in filtered {
            let fish = fishCount(for: trip, catches: catches, calendar: calendar)
            fishTotal += fish
            if fish == 0 { blank += 1 }
        }

        let successRate: Int?
        if filtered.isEmpty {
            successRate = nil
        } else {
            let successful = filtered.count - blank
            successRate = Int((Double(successful) / Double(filtered.count) * 100).rounded())
        }

        // Angeltage gesamt: eindeutige Kalendertage.
        let allDays = Set(filtered.map { calendar.startOfDay(for: $0.date) })

        // Angeltage je Gewässer: eindeutige Tage pro Gewässername.
        var daysPerWater: [String: Set<Date>] = [:]
        for trip in filtered {
            guard let name = trip.waterName, !name.isEmpty else { continue }
            daysPerWater[name, default: []].insert(calendar.startOfDay(for: trip.date))
        }
        let perWater = daysPerWater
            .map { TripWaterDays(name: $0.key, dayCount: $0.value.count) }
            .sorted {
                if $0.dayCount != $1.dayCount { return $0.dayCount > $1.dayCount }
                return $0.name < $1.name
            }

        return TripStats(tripCount: filtered.count,
                         blankCount: blank,
                         successRatePercent: successRate,
                         fishTotal: fishTotal,
                         anglingDayCount: allDays.count,
                         perWater: perWater)
    }

    /// Kennzahlen fürs Vereins-PDF (B1): Angeltage + Schneidertage im Jahr,
    /// optional auf EIN Gewässer gefiltert (wie die PDF-Zeilen selbst).
    static func reportNumbers(trips: [TripInput], catches: [CatchInput], year: Int,
                              waterName: String?,
                              calendar: Calendar = .current) -> (anglingDays: Int, blankTrips: Int)? {
        let scoped: [TripInput]
        if let waterName {
            scoped = trips.filter { $0.waterName == waterName }
        } else {
            scoped = trips
        }
        let scopedStats = Self.stats(trips: scoped, catches: catches,
                                     year: year, calendar: calendar)
        guard scopedStats.tripCount > 0 else { return nil }
        return (anglingDays: scopedStats.anglingDayCount, blankTrips: scopedStats.blankCount)
    }

    /// Zuordnung Fang → Trip (siehe Engine-Doku).
    static func belongs(_ entry: CatchInput, to trip: TripInput,
                        calendar: Calendar = .current) -> Bool {
        if let tripID = entry.tripID {
            return tripID == trip.id
        }
        guard let waterName = entry.waterName, waterName == trip.waterName else { return false }
        return calendar.isDate(entry.date, inSameDayAs: trip.date)
    }

    /// „2 h 30 min" / „45 min" — für Zeilen + Detail; nil bei nil.
    static func durationText(minutes: Int?) -> String? {
        guard let minutes, minutes > 0 else { return nil }
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        if rest == 0 { return "\(hours) h" }
        return "\(hours) h \(rest) min"
    }
}
