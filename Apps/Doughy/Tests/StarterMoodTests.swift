import Testing
import Foundation
@testable import Doughy

/// Alle Mood-Übergänge, Kühlschrank-Regel, Geburtstag-vs-Starving-Priorität —
/// mit fester Zeitzone Europe/Berlin (deterministisch, CI-unabhängig).
struct StarterMoodTests {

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

    private func mood(fedHoursAgo: Double, interval: Int = 24,
                      location: StarterLocation = .counter,
                      birthday: Date? = nil,
                      now: Date? = nil) -> StarterMood.Mood {
        let reference = now ?? date(2026, 8, 11, hour: 12)
        let lastFed = reference.addingTimeInterval(-fedHoursAgo * 3_600)
        return StarterMood.mood(lastFedAt: lastFed,
                                intervalHours: interval,
                                location: location,
                                birthday: birthday ?? date(2026, 8, 1),
                                now: reference,
                                calendar: cal)
    }

    // MARK: - Übergänge auf der Arbeitsplatte (24-h-Intervall)

    @Test func freshlyFedIsBubbly() {
        #expect(mood(fedHoursAgo: 0) == .bubbly)
        #expect(mood(fedHoursAgo: 11.9) == .bubbly)      // < 50 %
    }

    @Test func halfIntervalIsContent() {
        #expect(mood(fedHoursAgo: 12) == .content)       // exakt 50 %
        #expect(mood(fedHoursAgo: 19.2) == .peckish)     // exakt 80 % (= 19,2 h von 24 h)
        #expect(mood(fedHoursAgo: 19.0) == .content)     // knapp unter 80 %
    }

    @Test func dueIsHungry() {
        #expect(mood(fedHoursAgo: 24) == .hungry)        // exakt 100 %
        #expect(mood(fedHoursAgo: 23.9) == .peckish)
        #expect(mood(fedHoursAgo: 35.9) == .hungry)      // < 150 %
    }

    @Test func wayOverdueIsStarving() {
        #expect(mood(fedHoursAgo: 36) == .starving)      // exakt 150 %
        #expect(mood(fedHoursAgo: 100) == .starving)
    }

    @Test func customIntervalScalesThresholds() {
        // 12-h-Intervall: 6 h = 50 % → content.
        #expect(mood(fedHoursAgo: 6, interval: 12) == .content)
        #expect(mood(fedHoursAgo: 18, interval: 12) == .starving)   // 150 %
    }

    // MARK: - Kühlschrank

    @Test func fridgeSleepsThroughNormalHunger() {
        // 168-h-Intervall: selbst 300 h (~180 %) ist noch Schlaf.
        #expect(mood(fedHoursAgo: 300, interval: 168, location: .fridge) == .sleeping)
    }

    @Test func fridgeWakesUpHungryAfterDoubleInterval() {
        #expect(mood(fedHoursAgo: 337, interval: 168, location: .fridge) == .hungry) // > 200 %
        #expect(mood(fedHoursAgo: 336, interval: 168, location: .fridge) == .sleeping) // exakt 2×
    }

    // MARK: - Geburtstag

    @Test func anniversaryBeatsGoodMoods() {
        let birthday = date(2024, 8, 11)
        let now = date(2026, 8, 11, hour: 9)
        #expect(mood(fedHoursAgo: 2, birthday: birthday, now: now) == .birthday)
        #expect(mood(fedHoursAgo: 30, birthday: birthday, now: now) == .birthday) // hungry → trotzdem Party
    }

    @Test func starvingBeatsBirthday() {
        let birthday = date(2024, 8, 11)
        let now = date(2026, 8, 11, hour: 9)
        // 40 h bei 24-h-Intervall = 167 % → Hunger ist ehrlicher als Konfetti.
        #expect(mood(fedHoursAgo: 40, birthday: birthday, now: now) == .starving)
    }

    @Test func creationDayIsNotABirthday() {
        let birthday = date(2026, 8, 11, hour: 8)
        let now = date(2026, 8, 11, hour: 20)
        #expect(mood(fedHoursAgo: 2, birthday: birthday, now: now) == .bubbly)
    }

    @Test func nonAnniversaryDayIsNormal() {
        let birthday = date(2024, 8, 10)
        let now = date(2026, 8, 11, hour: 9)
        #expect(mood(fedHoursAgo: 2, birthday: birthday, now: now) == .bubbly)
    }

    @Test func fridgeCelebratesBirthdayToo() {
        let birthday = date(2025, 8, 11)
        let now = date(2026, 8, 11, hour: 9)
        #expect(mood(fedHoursAgo: 24, interval: 168, location: .fridge,
                     birthday: birthday, now: now) == .birthday)
    }

    @Test func isBirthdayMatchesAnniversaryOnly() {
        let birthday = date(2024, 5, 14)
        #expect(StarterMood.isBirthday(birthday: birthday,
                                       now: date(2026, 5, 14), calendar: cal))
        #expect(!StarterMood.isBirthday(birthday: birthday,
                                        now: date(2026, 5, 15), calendar: cal))
        #expect(!StarterMood.isBirthday(birthday: birthday,
                                        now: date(2024, 5, 14, hour: 18), calendar: cal))
    }

    // MARK: - Health & nächste Fütterung

    @Test func healthDropsFrom100ToZero() {
        let now = date(2026, 8, 11)
        #expect(StarterMood.healthPercent(lastFedAt: now, intervalHours: 24, now: now) == 100)
        // 18 h von 24 = 75 % des Intervalls → (1.5 − 0.75)/1.5 = 50 %.
        let fed18hAgo = now.addingTimeInterval(-18 * 3_600)
        #expect(StarterMood.healthPercent(lastFedAt: fed18hAgo, intervalHours: 24, now: now) == 50)
        let fed72hAgo = now.addingTimeInterval(-72 * 3_600)
        #expect(StarterMood.healthPercent(lastFedAt: fed72hAgo, intervalHours: 24, now: now) == 0)
    }

    @Test func nextFeedDateAddsInterval() {
        let fed = date(2026, 8, 10, hour: 8)
        let next = StarterMood.nextFeedDate(lastFedAt: fed, intervalHours: 24)
        // Kein exakter Double-Vergleich (Konvention) — Toleranz 0,5 s.
        #expect(abs(next.timeIntervalSince(date(2026, 8, 11, hour: 8))) < 0.5)
    }

    @Test func zeroIntervalIsSafe() {
        let now = date(2026, 8, 11)
        #expect(StarterMood.elapsedRatio(lastFedAt: now.addingTimeInterval(-3_600),
                                         intervalHours: 0, now: now) == 0)
    }
}
