import Foundation

/// Bedingungs-Muster aus den EIGENEN Fängen (B4): Tageszeit, Wetterlage, Mondphase,
/// bester Köder je Art. Bewusst KEIN generischer Beißindex und KEINE Vorhersage —
/// ehrlich gerahmt als „deine Muster aus deinen Fängen".
enum ConditionStatsEngine {

    /// 8 Tageszeit-Buckets à 3 Stunden (Index 0 = 0–3 Uhr).
    static let hourBucketCount = 8

    /// Bester Köder einer Art.
    struct SpeciesBait: Equatable {
        let speciesName: String
        let baitName: String
        let fishCount: Int
    }

    /// Σ Fische je Wetterlage.
    struct WeatherCount: Equatable {
        let condition: WeatherCondition
        let fishCount: Int
    }

    /// Σ Fische je Mondphase.
    struct MoonCount: Equatable {
        let phase: MoonPhase
        let fishCount: Int
    }

    struct Stats: Equatable {
        /// Σ count je 3-Stunden-Bucket (Index 0 = 0–3 Uhr … Index 7 = 21–24 Uhr).
        let hourBuckets: [Int]
        /// Σ count je Wetterlage — nur Fänge MIT Wetterangabe; Reihenfolge =
        /// `WeatherCondition.allCases`, Einträge mit 0 werden ausgelassen.
        let weatherCounts: [WeatherCount]
        /// Σ count je Mondphase (immer berechenbar); Reihenfolge = `MoonPhase.allCases`,
        /// Einträge mit 0 werden ausgelassen.
        let moonCounts: [MoonCount]
        /// Bester Köder je Art (Top-Arten nach Fischen, max. 6; nur Arten mit Köder-Fängen).
        let baitBySpecies: [SpeciesBait]
    }

    /// Aggregiert alle Bedingungs-Muster. `year == nil` = alle Jahre (Pro).
    static func stats(catches: [CatchInput], year: Int?,
                      calendar: Calendar = .current) -> Stats {
        let filtered = StatsEngine.filter(catches: catches, year: year, calendar: calendar)

        // ----- Tageszeit (3-h-Buckets) -----
        var hourBuckets = [Int](repeating: 0, count: hourBucketCount)
        for entry in filtered {
            let hour = calendar.component(.hour, from: entry.date)
            let index = min(max(hour / 3, 0), hourBucketCount - 1)
            hourBuckets[index] += entry.count
        }

        // ----- Wetterlage (nur erfasste) -----
        var weatherTotals: [WeatherCondition: Int] = [:]
        for entry in filtered {
            guard let raw = entry.weatherRaw,
                  let condition = WeatherCondition(rawValue: raw) else { continue }
            weatherTotals[condition, default: 0] += entry.count
        }
        let weatherCounts = WeatherCondition.allCases.compactMap { condition in
            weatherTotals[condition].map { WeatherCount(condition: condition, fishCount: $0) }
        }

        // ----- Mondphase (immer aus dem Fangdatum berechenbar) -----
        var moonTotals: [MoonPhase: Int] = [:]
        for entry in filtered {
            moonTotals[MoonPhase.phase(for: entry.date), default: 0] += entry.count
        }
        let moonCounts = MoonPhase.allCases.compactMap { phase in
            moonTotals[phase].map { MoonCount(phase: phase, fishCount: $0) }
        }

        return Stats(hourBuckets: hourBuckets,
                     weatherCounts: weatherCounts,
                     moonCounts: moonCounts,
                     baitBySpecies: baitBySpecies(in: filtered))
    }

    /// Index des stärksten Tageszeit-Buckets; bei Gleichstand der frühere; alle 0 → nil.
    static func bestHourBucket(_ buckets: [Int]) -> Int? {
        guard let maxValue = buckets.max(), maxValue > 0 else { return nil }
        return buckets.firstIndex(of: maxValue)
    }

    /// Achsen-Label eines Buckets, z. B. „6–9" (Ziffern sind locale-neutral).
    static func hourBucketLabel(_ index: Int) -> String {
        "\(index * 3)–\(index * 3 + 3)"
    }

    // MARK: - Helper

    /// Bester Köder je Art: Arten nach Fisch-Summe absteigend (max. 6), je Art der
    /// Köder mit den meisten Fischen (Gleichstand → Name aufsteigend). Normalisierung
    /// wie StatsEngine (getrimmt, case-insensitiv; Anzeige = zuerst erfasste Schreibweise).
    private static func baitBySpecies(in catches: [CatchInput]) -> [SpeciesBait] {
        struct SpeciesBucket {
            var displayName: String
            var firstCreatedAt: Date
            var totalFish: Int
            var baits: [String: (displayName: String, firstCreatedAt: Date, fish: Int)]
        }
        var buckets: [String: SpeciesBucket] = [:]
        for entry in catches {
            let species = entry.speciesName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !species.isEmpty else { continue }
            let speciesKey = species.lowercased()
            var bucket = buckets[speciesKey] ?? SpeciesBucket(displayName: species,
                                                              firstCreatedAt: entry.createdAt,
                                                              totalFish: 0, baits: [:])
            if entry.createdAt < bucket.firstCreatedAt {
                bucket.displayName = species
                bucket.firstCreatedAt = entry.createdAt
            }
            bucket.totalFish += entry.count
            if let bait = entry.bait?.trimmingCharacters(in: .whitespacesAndNewlines),
               !bait.isEmpty {
                let baitKey = bait.lowercased()
                var baitEntry = bucket.baits[baitKey]
                    ?? (displayName: bait, firstCreatedAt: entry.createdAt, fish: 0)
                if entry.createdAt < baitEntry.firstCreatedAt {
                    baitEntry.displayName = bait
                    baitEntry.firstCreatedAt = entry.createdAt
                }
                baitEntry.fish += entry.count
                bucket.baits[baitKey] = baitEntry
            }
            buckets[speciesKey] = bucket
        }

        return buckets.values
            .filter { !$0.baits.isEmpty }
            .sorted {
                if $0.totalFish != $1.totalFish { return $0.totalFish > $1.totalFish }
                return $0.displayName < $1.displayName
            }
            .prefix(6)
            .map { bucket in
                let best = bucket.baits.values.sorted {
                    if $0.fish != $1.fish { return $0.fish > $1.fish }
                    return $0.displayName < $1.displayName
                }[0]
                return SpeciesBait(speciesName: bucket.displayName,
                                   baitName: best.displayName,
                                   fishCount: best.fish)
            }
    }
}
