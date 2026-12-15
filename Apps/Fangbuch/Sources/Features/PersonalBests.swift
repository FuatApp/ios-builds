import Foundation

/// Personal Bests je Fischart (B2): längster und schwerster Fang je (normalisierter) Art.
/// Rein aus `CatchInput` ableitbar — kein Modell-Change, komplett pur + testbar.
/// Rekord-Regel bei Gleichstand: der FRÜHERE Fang hält den Rekord (Fangdatum,
/// Tie-Break `createdAt`) — ein späterer gleich großer Fang „stiehlt" kein PB.
enum PersonalBests {

    /// PB-Zeile für die Statistik-Übersicht.
    struct SpeciesBest: Equatable {
        let speciesName: String
        let bestLengthCm: Double?
        let bestLengthDate: Date?
        let bestWeightGrams: Int?
        let bestWeightDate: Date?
    }

    /// Alle Arten mit mindestens einem Maß (Länge ODER Gewicht), sortiert nach
    /// bestem Gewicht absteigend, dann bester Länge absteigend, dann Name aufsteigend.
    static func bests(catches: [CatchInput]) -> [SpeciesBest] {
        struct Bucket {
            var displayName: String
            var firstCreatedAt: Date
            var longest: CatchInput?
            var heaviest: CatchInput?
        }
        var buckets: [String: Bucket] = [:]
        for entry in catches {
            let trimmed = entry.speciesName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            var bucket = buckets[key] ?? Bucket(displayName: trimmed,
                                               firstCreatedAt: entry.createdAt,
                                               longest: nil, heaviest: nil)
            // Anzeige-Schreibweise = zuerst erfasster Eintrag (wie StatsEngine.ranking).
            if entry.createdAt < bucket.firstCreatedAt {
                bucket.displayName = trimmed
                bucket.firstCreatedAt = entry.createdAt
            }
            if entry.lengthCm != nil, beats(entry, current: bucket.longest, by: { $0.lengthCm }) {
                bucket.longest = entry
            }
            if entry.weightGrams != nil,
               beats(entry, current: bucket.heaviest, by: { $0.weightGrams.map(Double.init) }) {
                bucket.heaviest = entry
            }
            buckets[key] = bucket
        }
        return buckets.values
            .compactMap { bucket -> SpeciesBest? in
                guard bucket.longest != nil || bucket.heaviest != nil else { return nil }
                return SpeciesBest(speciesName: bucket.displayName,
                                   bestLengthCm: bucket.longest?.lengthCm,
                                   bestLengthDate: bucket.longest?.date,
                                   bestWeightGrams: bucket.heaviest?.weightGrams,
                                   bestWeightDate: bucket.heaviest?.date)
            }
            .sorted {
                let w0 = $0.bestWeightGrams ?? -1
                let w1 = $1.bestWeightGrams ?? -1
                if w0 != w1 { return w0 > w1 }
                let l0 = $0.bestLengthCm ?? -1
                let l1 = $1.bestLengthCm ?? -1
                if abs(l0 - l1) > 0.000_1 { return l0 > l1 }
                return $0.speciesName < $1.speciesName
            }
    }

    /// IDs aller Fänge, die aktuell einen Rekord (Länge ODER Gewicht) ihrer Art halten —
    /// für das PB-Badge in Liste + Detail.
    static func recordIDs(catches: [CatchInput]) -> Set<UUID> {
        struct Records { var longest: CatchInput?; var heaviest: CatchInput? }
        var perSpecies: [String: Records] = [:]
        for entry in catches {
            let key = entry.speciesName
                .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty else { continue }
            var records = perSpecies[key] ?? Records()
            if entry.lengthCm != nil, beats(entry, current: records.longest, by: { $0.lengthCm }) {
                records.longest = entry
            }
            if entry.weightGrams != nil,
               beats(entry, current: records.heaviest, by: { $0.weightGrams.map(Double.init) }) {
                records.heaviest = entry
            }
            perSpecies[key] = records
        }
        var ids: Set<UUID> = []
        for records in perSpecies.values {
            if let longest = records.longest { ids.insert(longest.id) }
            if let heaviest = records.heaviest { ids.insert(heaviest.id) }
        }
        return ids
    }

    // MARK: - Helper

    /// `candidate` schlägt `current`, wenn der Wert strikt größer ist ODER bei
    /// Gleichstand (Toleranz) das Datum/`createdAt` FRÜHER liegt.
    private static func beats(_ candidate: CatchInput, current: CatchInput?,
                              by value: (CatchInput) -> Double?) -> Bool {
        guard let candidateValue = value(candidate) else { return false }
        guard let current, let currentValue = value(current) else { return true }
        if abs(candidateValue - currentValue) > 0.000_1 {
            return candidateValue > currentValue
        }
        if candidate.date != current.date { return candidate.date < current.date }
        return candidate.createdAt < current.createdAt
    }
}
