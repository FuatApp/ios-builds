import Foundation

public struct DailyResult: Codable, Hashable, Sendable {
    public let day: Int
    public let earned: Int
    public let act: Int

    public init(day: Int, earned: Int, act: Int) {
        self.day = day
        self.earned = earned
        self.act = act
    }
}

/// Fortschritt über Läufe hinweg (RULES.md §9) — wird immer gutgeschrieben.
public struct MetaState: Codable, Hashable, Sendable {
    public var stamps: Set<String>
    public var runs: Int
    public var wins: Int
    public var bestAct: Int
    public var bestEarned: Int
    public var difficultyUnlocked: Int
    /// Schlüssel "yyyymmdd", bester Wert je Tag.
    public var dailyResults: [String: DailyResult]

    public init() {
        stamps = []
        runs = 0
        wins = 0
        bestAct = 0
        bestEarned = 0
        difficultyUnlocked = 1
        dailyResults = [:]
    }

    /// Upgrades, deren Stempelschwelle erreicht ist (Katalogreihenfolge).
    public func unlockedUpgrades(catalog: Catalog) -> [String] {
        catalog.upgrades.filter { stamps.count >= $0.stamps }.map { $0.id }
    }

    public mutating func stamp(_ itemIds: [String]) {
        stamps.formUnion(itemIds)
    }

    /// Nach Laufende (auch Scheitern). Sieg = Saison gewonnen (Akt 3 bezahlt).
    public mutating func record(run: RunState) {
        runs += 1
        stamp(run.foundItemIds)
        if run.seasonWon {
            wins += 1
            difficultyUnlocked = max(difficultyUnlocked, min(10, run.difficulty + 1))
        }
        bestAct = max(bestAct, run.act)
        bestEarned = max(bestEarned, run.earned)
        if run.daily {
            let key = String(run.seed)
            if let old = dailyResults[key], old.earned >= run.earned { return }
            dailyResults[key] = DailyResult(day: Int(truncatingIfNeeded: run.seed), earned: run.earned, act: run.act)
        }
    }

    /// Tageslauf-Seed `yyyymmdd`.
    public static func dailySeed(for date: Date, calendar: Calendar) -> UInt64 {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        let v = (c.year ?? 0) * 10_000 + (c.month ?? 0) * 100 + (c.day ?? 0)
        return UInt64(max(v, 0))
    }
}

/// Spielstand auf Platte: `run.json` und `meta.json`, atomar geschrieben.
public struct SaveStore: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    private var runURL: URL { directory.appendingPathComponent("run.json") }
    private var metaURL: URL { directory.appendingPathComponent("meta.json") }

    private func ensureDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    public func loadRun() -> RunState? {
        guard let d = try? Data(contentsOf: runURL) else { return nil }
        return try? JSONDecoder().decode(RunState.self, from: d)
    }

    /// `nil` löscht den gespeicherten Lauf.
    public func saveRun(_ run: RunState?) throws {
        guard let run else {
            if FileManager.default.fileExists(atPath: runURL.path) {
                try FileManager.default.removeItem(at: runURL)
            }
            return
        }
        try ensureDirectory()
        try JSONEncoder().encode(run).write(to: runURL, options: .atomic)
    }

    public func loadMeta() -> MetaState {
        guard let d = try? Data(contentsOf: metaURL),
              let m = try? JSONDecoder().decode(MetaState.self, from: d) else { return MetaState() }
        return m
    }

    public func saveMeta(_ meta: MetaState) throws {
        try ensureDirectory()
        try JSONEncoder().encode(meta).write(to: metaURL, options: .atomic)
    }
}
