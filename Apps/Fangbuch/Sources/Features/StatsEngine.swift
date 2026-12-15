import Foundation
import SwiftData

/// Leichtgewichtiger, SwiftData-freier Eingabewert für alle Rechenfunktionen —
/// hält `StatsEngine`/`ClubReportPDF`/`FreeLimit` pur und ohne Container testbar.
struct CatchInput {
    let speciesName: String
    let count: Int
    let date: Date
    let lengthCm: Double?
    let weightGrams: Int?
    let bait: String?
    let waterName: String?
    let createdAt: Date
    /// Stabile Identität (PB-Ermittlung/CSV); Default reicht für reine Aggregat-Tests.
    let id: UUID
    /// `WeatherCondition`-RawValue (B4) — manuell erfasst, optional.
    let weatherRaw: String?
    /// Lufttemperatur in °C (B4), optional.
    let airTempCelsius: Int?
    /// Notizen (B5/CSV), optional.
    let notes: String?
    /// Explizit zugeordneter Ausflug (B1), optional.
    let tripID: UUID?

    init(speciesName: String,
         count: Int = 1,
         date: Date,
         lengthCm: Double? = nil,
         weightGrams: Int? = nil,
         bait: String? = nil,
         waterName: String? = nil,
         createdAt: Date = .now,
         id: UUID = UUID(),
         weatherRaw: String? = nil,
         airTempCelsius: Int? = nil,
         notes: String? = nil,
         tripID: UUID? = nil) {
        self.speciesName = speciesName
        self.count = count
        self.date = date
        self.lengthCm = lengthCm
        self.weightGrams = weightGrams
        self.bait = bait
        self.waterName = waterName
        self.createdAt = createdAt
        self.id = id
        self.weatherRaw = weatherRaw
        self.airTempCelsius = airTempCelsius
        self.notes = notes
        self.tripID = tripID
    }
}

extension Catch {
    /// Abbildung des SwiftData-Modells auf den puren Eingabewert.
    var statsInput: CatchInput {
        CatchInput(speciesName: speciesName,
                   count: count,
                   date: date,
                   lengthCm: lengthCm,
                   weightGrams: weightGrams,
                   bait: bait,
                   waterName: water?.name,
                   createdAt: createdAt,
                   id: id,
                   weatherRaw: weatherRaw,
                   airTempCelsius: airTempCelsius,
                   notes: notes,
                   tripID: trip?.id)
    }
}

/// Ein Name mit Fisch-Summe (Arten-/Köder-Ranking).
struct NameCount: Equatable {
    let name: String
    let fishCount: Int
}

/// Größter Fang: max nach Gewicht; ohne jedes Gewicht: max nach Länge; sonst nil (§5.3).
struct BiggestCatch: Equatable {
    let speciesName: String
    let lengthCm: Double?
    let weightGrams: Int?
}

struct CatchStats: Equatable {
    /// Anzahl Einträge.
    let entryCount: Int
    /// Σ count (Anzahl Fische).
    let fishCount: Int
    /// Absteigend nach fishCount, dann Name aufsteigend.
    let speciesCounts: [NameCount]
    /// 12 Werte (Index 0 = Januar), Σ count je Fangmonat.
    let monthCounts: [Int]
    /// Top 5; Fänge ohne Köder ignoriert.
    let baitRanking: [NameCount]
    /// Schwerster Fang; ohne Gewichte: längster; sonst nil.
    let biggest: BiggestCatch?
}

/// Reine, zustandslose Statistik-Funktionen (§5). Datumsarithmetik ausschließlich
/// über den injizierten `Calendar` — nie `Date()` tief in der Logik.
enum StatsEngine {

    /// Aggregiert alle Kennzahlen. `year == nil` = alle Jahre (Pro).
    /// Arten-Vergleich case-insensitiv getrimmt; Anzeige mit der zuerst erfassten Schreibweise.
    static func stats(catches: [CatchInput], year: Int?,
                      calendar: Calendar = .current) -> CatchStats {
        let filtered = filter(catches: catches, year: year, calendar: calendar)

        let entryCount = filtered.count
        let fishCount = filtered.reduce(0) { $0 + $1.count }

        // ----- Arten (normalisiert; Anzeige = zuerst erfasste Schreibweise) -----
        let speciesCounts = ranking(
            of: filtered.map { (name: $0.speciesName, count: $0.count, createdAt: $0.createdAt) },
            limit: nil)

        // ----- Monate (Index 0 = Januar, Σ count) -----
        var monthCounts = [Int](repeating: 0, count: 12)
        for entry in filtered {
            let month = calendar.component(.month, from: entry.date)
            if (1...12).contains(month) {
                monthCounts[month - 1] += entry.count
            }
        }

        // ----- Köder (Top 5, ohne Köder ignoriert) -----
        let baitEntries: [(name: String, count: Int, createdAt: Date)] = filtered.compactMap { entry in
            guard let bait = entry.bait?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !bait.isEmpty else { return nil }
            return (name: bait, count: entry.count, createdAt: entry.createdAt)
        }
        let baitRanking = ranking(of: baitEntries, limit: 5)

        return CatchStats(entryCount: entryCount,
                          fishCount: fishCount,
                          speciesCounts: speciesCounts,
                          monthCounts: monthCounts,
                          baitRanking: baitRanking,
                          biggest: biggest(in: filtered))
    }

    /// Index des Maximums; bei Gleichstand der früheste Monat; alle 0 → nil (§5.2).
    static func bestMonth(monthCounts: [Int]) -> Int? {
        guard let maxValue = monthCounts.max(), maxValue > 0 else { return nil }
        return monthCounts.firstIndex(of: maxValue)
    }

    /// Filtert auf das Kalenderjahr des Fangdatums (`year == nil` = alle Jahre).
    static func filter(catches: [CatchInput], year: Int?,
                       calendar: Calendar = .current) -> [CatchInput] {
        guard let year else { return catches }
        return catches.filter { calendar.component(.year, from: $0.date) == year }
    }

    /// Alle Kalenderjahre mit Fängen, absteigend (für Jahres-Picker in Statistik/Export).
    static func years(of catches: [CatchInput], calendar: Calendar = .current) -> [Int] {
        let years = Set(catches.map { calendar.component(.year, from: $0.date) })
        return years.sorted(by: >)
    }

    // MARK: - Helpers

    /// Normalisiert Namen (getrimmt, case-insensitiv), summiert `count`, sortiert
    /// absteigend nach fishCount, dann Name aufsteigend. Anzeige-Schreibweise =
    /// zuerst erfasster Eintrag (nach `createdAt`).
    private static func ranking(of entries: [(name: String, count: Int, createdAt: Date)],
                                limit: Int?) -> [NameCount] {
        struct Bucket {
            var displayName: String
            var firstCreatedAt: Date
            var fishCount: Int
        }
        var buckets: [String: Bucket] = [:]
        for entry in entries {
            let trimmed = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            if var bucket = buckets[key] {
                bucket.fishCount += entry.count
                if entry.createdAt < bucket.firstCreatedAt {
                    bucket.displayName = trimmed
                    bucket.firstCreatedAt = entry.createdAt
                }
                buckets[key] = bucket
            } else {
                buckets[key] = Bucket(displayName: trimmed,
                                      firstCreatedAt: entry.createdAt,
                                      fishCount: entry.count)
            }
        }
        var result = buckets.values
            .map { NameCount(name: $0.displayName, fishCount: $0.fishCount) }
            .sorted {
                if $0.fishCount != $1.fishCount { return $0.fishCount > $1.fishCount }
                return $0.name < $1.name
            }
        if let limit, result.count > limit {
            result = Array(result.prefix(limit))
        }
        return result
    }

    /// §5.3: max nach Gewicht; Einträge ohne Gewicht nur berücksichtigen, wenn KEIN
    /// Eintrag ein Gewicht hat (dann max nach Länge); weder Gewicht noch Länge → nil.
    private static func biggest(in catches: [CatchInput]) -> BiggestCatch? {
        let weighted = catches.filter { $0.weightGrams != nil }
        if !weighted.isEmpty {
            let best = weighted.max { ($0.weightGrams ?? 0) < ($1.weightGrams ?? 0) }
            return best.map {
                BiggestCatch(speciesName: $0.speciesName,
                             lengthCm: $0.lengthCm, weightGrams: $0.weightGrams)
            }
        }
        let measured = catches.filter { $0.lengthCm != nil }
        guard !measured.isEmpty else { return nil }
        let best = measured.max { ($0.lengthCm ?? 0) < ($1.lengthCm ?? 0) }
        return best.map {
            BiggestCatch(speciesName: $0.speciesName,
                         lengthCm: $0.lengthCm, weightGrams: $0.weightGrams)
        }
    }
}
