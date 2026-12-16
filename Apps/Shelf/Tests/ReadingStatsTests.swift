import Testing
import Foundation
@testable import Shelf

@Suite("ReadingStats")
struct ReadingStatsTests {
    private let cal = Calendar.current
    private func day(_ offset: Int) -> Date {
        cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: .now))!
    }

    @Test func streakCountsTodayAndYesterday() {
        let sessions = [
            ReadingSession(date: day(0), pagesRead: 10),
            ReadingSession(date: day(-1), pagesRead: 20)
        ]
        let stats = ReadingStats(books: [], sessions: sessions)
        #expect(stats.currentStreak == 2)
    }

    @Test func streakIsZeroWhenGapBeforeYesterday() {
        let sessions = [ReadingSession(date: day(-2), pagesRead: 5)]
        let stats = ReadingStats(books: [], sessions: sessions)
        #expect(stats.currentStreak == 0)
    }

    @Test func emptyHasNoStreak() {
        #expect(ReadingStats(books: [], sessions: []).currentStreak == 0)
    }

    @Test func pagesThisYearSumsOnlyThisYear() {
        let thisYear = ReadingSession(date: day(0), pagesRead: 30)
        let lastYear = ReadingSession(date: cal.date(byAdding: .year, value: -1, to: day(0))!, pagesRead: 99)
        let stats = ReadingStats(books: [], sessions: [thisYear, lastYear])
        #expect(stats.pagesReadThisYear == 30)
    }

    @Test func booksFinishedThisYearCounted() {
        let finished = Book(title: "A", status: .finished)
        finished.dateFinished = day(0)
        let reading = Book(title: "B", status: .reading)
        let stats = ReadingStats(books: [finished, reading], sessions: [])
        #expect(stats.booksFinishedThisYear.count == 1)
    }
}
