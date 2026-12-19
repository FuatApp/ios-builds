import Testing
import Foundation
@testable import Doughy

/// Streak-Toleranz, Geburtstage, Fütterungs-/Brot-Zähler — Zeitzone Europe/Berlin fest.
struct MilestoneEngineTests {

    private let cal: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 8) -> Date {
        cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    /// Tägliche Fütterungen ab `start` (Abstand exakt `gapHours`).
    private func feedings(start: Date, count: Int, gapHours: Double = 24) -> [Date] {
        (0..<count).map { start.addingTimeInterval(Double($0) * gapHours * 3_600) }
    }

    // MARK: - Alter

    @Test func ageMilestonesAppearInOrder() {
        let birthday = date(2024, 6, 1)
        let now = date(2026, 8, 11)
        let milestones = MilestoneEngine.milestones(birthday: birthday, feedingDates: [],
                                                    bakeDates: [], intervalHours: 24,
                                                    now: now, calendar: cal)
        let ids = milestones.map(\.id)
        #expect(ids.contains("age.week.1"))
        #expect(ids.contains("age.month.1"))
        #expect(ids.contains("age.month.3"))
        #expect(ids.contains("age.month.6"))
        #expect(ids.contains("age.year.1"))
        #expect(ids.contains("age.year.2"))
        #expect(!ids.contains("age.year.3"))   // liegt in der Zukunft
        // Chronologisch sortiert.
        #expect(milestones == milestones.sorted { $0.date < $1.date })
    }

    @Test func youngStarterHasNoAgeMilestones() {
        let birthday = date(2026, 8, 10)
        let now = date(2026, 8, 11)
        let milestones = MilestoneEngine.milestones(birthday: birthday, feedingDates: [],
                                                    bakeDates: [], intervalHours: 24,
                                                    now: now, calendar: cal)
        #expect(milestones.filter { $0.id.hasPrefix("age.") }.isEmpty)
    }

    @Test func yearlyMilestoneCarriesYearNumber() {
        let birthday = date(2023, 8, 11)
        let now = date(2026, 8, 12)
        let years = MilestoneEngine.ageMilestones(birthday: birthday, now: now, calendar: cal)
            .filter { $0.id.hasPrefix("age.year.") }
        #expect(years.count == 3)
        #expect(years.last?.titleValue == 3)
    }

    // MARK: - Zähler

    @Test func feedingCountersFireAtExactCount() {
        let start = date(2026, 1, 1)
        let feeds = feedings(start: start, count: 50)
        let milestones = MilestoneEngine.milestones(birthday: date(2025, 12, 1),
                                                    feedingDates: feeds, bakeDates: [],
                                                    intervalHours: 24,
                                                    now: date(2026, 8, 11), calendar: cal)
        let ids = milestones.map(\.id)
        #expect(ids.contains("feedings.10"))
        #expect(ids.contains("feedings.50"))
        #expect(!ids.contains("feedings.100"))
        // Datum = Zeitpunkt der 10. Fütterung, nicht „jetzt".
        let tenth = milestones.first { $0.id == "feedings.10" }
        #expect(tenth?.date == feeds[9])
    }

    @Test func bakeCountersIncludeFirstBread() {
        let milestones = MilestoneEngine.milestones(birthday: date(2026, 1, 1),
                                                    feedingDates: [],
                                                    bakeDates: [date(2026, 3, 1)],
                                                    intervalHours: 24,
                                                    now: date(2026, 8, 11), calendar: cal)
        #expect(milestones.contains { $0.id == "bakes.1" })
        #expect(!milestones.contains { $0.id == "bakes.10" })
    }

    @Test func futureDatesAreIgnored() {
        let now = date(2026, 8, 11)
        let milestones = MilestoneEngine.milestones(birthday: date(2026, 1, 1),
                                                    feedingDates: [date(2026, 9, 1)],
                                                    bakeDates: [date(2026, 12, 24)],
                                                    intervalHours: 24,
                                                    now: now, calendar: cal)
        #expect(!milestones.contains { $0.id == "bakes.1" })
    }

    // MARK: - Streak (±25 % Toleranz, FREUNDLICH)

    @Test func onTimeFeedingsBuildStreak() {
        let feeds = feedings(start: date(2026, 7, 1), count: 7, gapHours: 24)
        #expect(MilestoneEngine.currentStreak(feedingDates: feeds, intervalHours: 24) == 7)
    }

    @Test func toleranceAllowsUpTo125Percent() {
        // 30 h Abstand bei 24-h-Intervall = exakt 125 % → noch pünktlich.
        let feeds = feedings(start: date(2026, 7, 1), count: 5, gapHours: 30)
        #expect(MilestoneEngine.currentStreak(feedingDates: feeds, intervalHours: 24) == 5)
    }

    @Test func lateFeedingResetsOnlyTheStreak() {
        // 4 pünktliche, dann 40 h Lücke, dann 3 pünktliche → Streak = 3 (nicht 0!).
        let early = feedings(start: date(2026, 7, 1), count: 4, gapHours: 24)
        let lateStart = early.last!.addingTimeInterval(40 * 3_600)
        let late = feedings(start: lateStart, count: 3, gapHours: 24)
        let streak = MilestoneEngine.currentStreak(feedingDates: early + late,
                                                   intervalHours: 24)
        #expect(streak == 3)
    }

    @Test func earlyFeedingNeverBreaksTheStreak() {
        // Früher füttern ist nie schlecht (kein Bestrafen) — nur Überziehen bricht.
        let feeds = feedings(start: date(2026, 7, 1), count: 6, gapHours: 10)
        #expect(MilestoneEngine.currentStreak(feedingDates: feeds, intervalHours: 24) == 6)
    }

    @Test func singleFeedingCountsAsOne() {
        #expect(MilestoneEngine.currentStreak(feedingDates: [date(2026, 8, 1)],
                                              intervalHours: 24) == 1)
        #expect(MilestoneEngine.currentStreak(feedingDates: [], intervalHours: 24) == 0)
    }

    @Test func streakMilestonesFollowCurrentStreak() {
        let feeds = feedings(start: date(2026, 6, 1), count: 12, gapHours: 24)
        let milestones = MilestoneEngine.milestones(birthday: date(2026, 5, 1),
                                                    feedingDates: feeds, bakeDates: [],
                                                    intervalHours: 24,
                                                    now: date(2026, 8, 11), calendar: cal)
        let ids = milestones.map(\.id)
        #expect(ids.contains("streak.5"))
        #expect(ids.contains("streak.10"))
        #expect(!ids.contains("streak.25"))
    }
}
