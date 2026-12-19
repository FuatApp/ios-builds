import Foundation

/// Erkennt Meilensteine aus den Daten eines Starters: Alter, Fütterungs-/Brot-Zähler
/// und pünktliche Fütterungs-Streaks. Pure Logik, keine Persistenz — die UI merkt sich
/// gezeigte Meilensteine über die stabile `id` in UserDefaults.
enum MilestoneEngine {

    struct Milestone: Equatable, Identifiable {
        /// Stabil über Läufe hinweg (z. B. "age.year.2", "feedings.50", "streak.10").
        let id: String
        /// Localizable-Key (Format-Keys nehmen `titleValue` als Argument).
        let titleKey: String
        /// Zahl fürs Format-Argument (Jahre, Zähler …); 0 = kein Argument.
        let titleValue: Int
        /// Zeitpunkt des Erreichens (für Sortierung/Card).
        let date: Date
        /// SF-Symbol der Card.
        let symbol: String
    }

    /// Streak-Toleranz: ±25 % des Intervalls gilt als pünktlich — FREUNDLICH, kein
    /// Bestrafen. Eine verpasste Fütterung resettet nur den Streak, nie die Historie.
    static let streakTolerance = 0.25
    static let feedingCountSteps = [10, 50, 100]
    static let bakeCountSteps = [1, 10, 25]
    static let streakSteps = [5, 10, 25, 50]

    /// Alle bis `now` erreichten Meilensteine (sortiert nach Datum).
    static func milestones(birthday: Date,
                           feedingDates: [Date],
                           bakeDates: [Date],
                           intervalHours: Int,
                           now: Date,
                           calendar: Calendar) -> [Milestone] {
        var result: [Milestone] = []
        result += ageMilestones(birthday: birthday, now: now, calendar: calendar)
        result += countMilestones(dates: feedingDates, steps: feedingCountSteps, now: now,
                                  idPrefix: "feedings", titleKey: "milestone.feedings %lld",
                                  symbol: "fork.knife")
        result += countMilestones(dates: bakeDates, steps: bakeCountSteps, now: now,
                                  idPrefix: "bakes", titleKey: "milestone.bakes %lld",
                                  symbol: "birthday.cake.fill")
        result += streakMilestones(feedingDates: feedingDates, intervalHours: intervalHours,
                                   now: now)
        return result.sorted { $0.date < $1.date }
    }

    // MARK: - Alter

    /// 1 Woche, 1/3/6 Monate, jedes volle Jahr (= Geburtstag).
    static func ageMilestones(birthday: Date, now: Date, calendar: Calendar) -> [Milestone] {
        var result: [Milestone] = []
        func add(_ id: String, _ key: String, _ value: Int, _ date: Date?, _ symbol: String) {
            guard let date, date <= now else { return }
            result.append(Milestone(id: id, titleKey: key, titleValue: value,
                                    date: date, symbol: symbol))
        }
        add("age.week.1", "milestone.age.week", 0,
            calendar.date(byAdding: .day, value: 7, to: birthday), "sparkles")
        add("age.month.1", "milestone.age.months %lld", 1,
            calendar.date(byAdding: .month, value: 1, to: birthday), "sparkles")
        add("age.month.3", "milestone.age.months %lld", 3,
            calendar.date(byAdding: .month, value: 3, to: birthday), "sparkles")
        add("age.month.6", "milestone.age.months %lld", 6,
            calendar.date(byAdding: .month, value: 6, to: birthday), "sparkles")
        var year = 1
        while let anniversary = calendar.date(byAdding: .year, value: year, to: birthday),
              anniversary <= now {
            add("age.year.\(year)", "milestone.age.years %lld", year, anniversary,
                "birthday.cake.fill")
            year += 1
            if year > 200 { break }   // Absurd-Guard gegen manipulierte Daten
        }
        return result
    }

    // MARK: - Zähler

    private static func countMilestones(dates: [Date], steps: [Int], now: Date,
                                        idPrefix: String, titleKey: String,
                                        symbol: String) -> [Milestone] {
        let sorted = dates.filter { $0 <= now }.sorted()
        return steps.compactMap { step in
            guard sorted.count >= step else { return nil }
            return Milestone(id: "\(idPrefix).\(step)", titleKey: titleKey, titleValue: step,
                            date: sorted[step - 1], symbol: symbol)
        }
    }

    // MARK: - Streak

    /// Aktueller Streak: Anzahl der jüngsten Fütterungen in Folge, deren Abstand zur
    /// vorherigen innerhalb von Intervall ± 25 % lag. Die erste Fütterung zählt als 1.
    static func currentStreak(feedingDates: [Date], intervalHours: Int) -> Int {
        let sorted = feedingDates.sorted()
        guard !sorted.isEmpty, intervalHours > 0 else { return 0 }
        let interval = TimeInterval(intervalHours) * 3_600
        let upper = interval * (1 + streakTolerance)

        var streak = 1
        var index = sorted.count - 1
        while index > 0 {
            let gap = sorted[index].timeIntervalSince(sorted[index - 1])
            // Zu spät = Streak-Bruch. Früher füttern ist nie schlecht (kein Bestrafen) —
            // nur Überziehen über die Toleranz hinaus bricht die Serie.
            guard gap <= upper else { break }
            streak += 1
            index -= 1
        }
        return streak
    }

    private static func streakMilestones(feedingDates: [Date], intervalHours: Int,
                                         now: Date) -> [Milestone] {
        let streak = currentStreak(feedingDates: feedingDates.filter { $0 <= now },
                                   intervalHours: intervalHours)
        let latest = feedingDates.filter { $0 <= now }.max() ?? now
        return streakSteps.compactMap { step in
            guard streak >= step else { return nil }
            return Milestone(id: "streak.\(step)", titleKey: "milestone.streak %lld",
                            titleValue: step, date: latest, symbol: "flame.fill")
        }
    }
}
