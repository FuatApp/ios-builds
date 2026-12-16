import Foundation

/// Reine Berechnungslogik (On-Device, testbar) für Streaks & Jahres-Statistik.
struct ReadingStats {
    let books: [Book]
    let sessions: [ReadingSession]
    var calendar: Calendar = .current

    /// Aktuelle Tages-Streak: zusammenhängende Tage mit mind. einer Session, endend heute/gestern.
    var currentStreak: Int {
        let days = Set(sessions.map { calendar.startOfDay(for: $0.date) })
        guard !days.isEmpty else { return 0 }
        var streak = 0
        var day = calendar.startOfDay(for: .now)
        // Erlaubt, dass heute noch nicht gelesen wurde, aber gestern schon.
        if !days.contains(day) {
            guard let prev = calendar.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = prev
            if !days.contains(day) { return 0 }
        }
        while days.contains(day) {
            streak += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return streak
    }

    var booksFinishedThisYear: [Book] {
        let year = calendar.component(.year, from: .now)
        return books.filter {
            $0.status == .finished
            && ($0.dateFinished.map { calendar.component(.year, from: $0) == year } ?? false)
        }
    }

    var pagesReadThisYear: Int {
        let year = calendar.component(.year, from: .now)
        return sessions
            .filter { calendar.component(.year, from: $0.date) == year }
            .reduce(0) { $0 + $1.pagesRead }
    }

    var minutesReadThisYear: Int {
        let year = calendar.component(.year, from: .now)
        return sessions
            .filter { calendar.component(.year, from: $0.date) == year }
            .reduce(0) { $0 + $1.minutes }
    }

    /// Tage des aktuellen Jahres mit Lese-Aktivität → für das teilbare Streak-Grid.
    var activeDaysThisYear: Set<Int> {
        let year = calendar.component(.year, from: .now)
        var set = Set<Int>()
        for session in sessions where calendar.component(.year, from: session.date) == year {
            if let day = calendar.ordinality(of: .day, in: .year, for: session.date) {
                set.insert(day)
            }
        }
        return set
    }
}
