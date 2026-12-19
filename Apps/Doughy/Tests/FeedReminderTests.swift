import Testing
import Foundation
@testable import Doughy

/// Erinnerungs-Zeitpunkte (90 % / 120 % des Intervalls) + Ruhezeit-Verschiebung 22–8 Uhr.
struct FeedReminderTests {

    private let cal: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int,
                      hour: Int = 12, minute: Int = 0) -> Date {
        cal.date(from: DateComponents(year: year, month: month, day: day,
                                      hour: hour, minute: minute))!
    }

    // MARK: - Ruhezeit-Verschiebung

    @Test func daytimeIsUntouched() {
        let noon = date(2026, 8, 1, hour: 12, minute: 30)
        #expect(FeedReminder.shiftedOutOfQuietHours(noon, calendar: cal) == noon)
    }

    @Test func lateEveningMovesToNextMorning() {
        let night = date(2026, 8, 1, hour: 23, minute: 15)
        let shifted = FeedReminder.shiftedOutOfQuietHours(night, calendar: cal)
        #expect(shifted == date(2026, 8, 2, hour: 8, minute: 0))
    }

    @Test func earlyMorningMovesToSameMorning() {
        let early = date(2026, 8, 2, hour: 3, minute: 45)
        let shifted = FeedReminder.shiftedOutOfQuietHours(early, calendar: cal)
        #expect(shifted == date(2026, 8, 2, hour: 8, minute: 0))
    }

    @Test func boundariesAreRespected() {
        // 22:00 gehört zur Ruhezeit → Folgetag 8:00. 8:00 ist bereits erlaubt.
        let tenPM = date(2026, 8, 1, hour: 22, minute: 0)
        #expect(FeedReminder.shiftedOutOfQuietHours(tenPM, calendar: cal)
                == date(2026, 8, 2, hour: 8, minute: 0))
        let eightAM = date(2026, 8, 1, hour: 8, minute: 0)
        #expect(FeedReminder.shiftedOutOfQuietHours(eightAM, calendar: cal) == eightAM)
        let sevenFiftyNine = date(2026, 8, 1, hour: 7, minute: 59)
        #expect(FeedReminder.shiftedOutOfQuietHours(sevenFiftyNine, calendar: cal)
                == date(2026, 8, 1, hour: 8, minute: 0))
    }

    // MARK: - Plan (90 % / 120 %)

    @Test func planComputesBothReminderTimes() {
        // Gefüttert 01.08. 10:00, Intervall 24 h:
        // 90 % = 21,6 h → 02.08. 07:36 → Ruhezeit → 02.08. 08:00.
        // 120 % = 28,8 h → 02.08. 14:48 (unverändert).
        let fed = date(2026, 8, 1, hour: 10)
        let plan = FeedReminder.plan(lastFedAt: fed, intervalHours: 24,
                                     now: fed, calendar: cal)
        #expect(plan.upcoming == date(2026, 8, 2, hour: 8, minute: 0))
        #expect(plan.overdue == date(2026, 8, 2, hour: 14, minute: 48))
    }

    @Test func pastRemindersAreDropped() {
        let fed = date(2026, 8, 1, hour: 10)
        // „Jetzt" nach der 90 %-Marke, vor der 120 %-Marke.
        let now = date(2026, 8, 2, hour: 12)
        let plan = FeedReminder.plan(lastFedAt: fed, intervalHours: 24,
                                     now: now, calendar: cal)
        #expect(plan.upcoming == nil)
        #expect(plan.overdue == date(2026, 8, 2, hour: 14, minute: 48))
    }

    @Test func fullyOverdueHasNoReminders() {
        let fed = date(2026, 8, 1, hour: 10)
        let now = date(2026, 8, 5, hour: 12)
        let plan = FeedReminder.plan(lastFedAt: fed, intervalHours: 24,
                                     now: now, calendar: cal)
        #expect(plan.upcoming == nil)
        #expect(plan.overdue == nil)
    }

    @Test func collidingRemindersKeepOnlyTheUrgentOne() {
        // Intervall 10 h, gefüttert 14:00: 90 % = 23:00 → Ruhezeit → 8:00 Folgetag;
        // 120 % = 02:00 → Ruhezeit → 8:00 Folgetag. Gleiche Minute → nur „hungrig!" bleibt.
        let fed = date(2026, 8, 1, hour: 14)
        let plan = FeedReminder.plan(lastFedAt: fed, intervalHours: 10,
                                     now: fed, calendar: cal)
        #expect(plan.upcoming == nil)
        #expect(plan.overdue == date(2026, 8, 2, hour: 8, minute: 0))
    }

    @Test func fridgeIntervalPlansDaysAhead() {
        // 168 h: 90 % = 151,2 h → 6 Tage + 7,2 h nach Fütterung So 10:00 → Sa 17:12.
        let fed = date(2026, 8, 2, hour: 10)   // Sonntag
        let plan = FeedReminder.plan(lastFedAt: fed, intervalHours: 168,
                                     now: fed, calendar: cal)
        #expect(plan.upcoming == date(2026, 8, 8, hour: 17, minute: 12))
    }
}
