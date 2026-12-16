import Foundation
import SwiftData

/// Demo-Inhalte für Store-Screenshots. Wird NUR mit dem Launch-Argument
/// `-uiScreenshots` befüllt (Screenshot-CI) — nie im normalen Betrieb.
@MainActor
enum DemoData {

    static func seedIfRequested(into container: ModelContainer) {
        guard CommandLine.arguments.contains("-uiScreenshots") else { return }
        let context = container.mainContext
        let existing = (try? context.fetchCount(FetchDescriptor<Book>())) ?? 0
        guard existing == 0 else { return }

        let cal = Calendar.current
        func daysAgo(_ n: Int) -> Date { cal.date(byAdding: .day, value: -n, to: .now) ?? .now }

        let hailMary = Book(title: "Project Hail Mary", author: "Andy Weir",
                            totalPages: 476, status: .reading, currentPage: 213)
        let fourthWing = Book(title: "Fourth Wing", author: "Rebecca Yarros",
                              totalPages: 512, status: .reading, currentPage: 87)
        let midnight = Book(title: "The Midnight Library", author: "Matt Haig",
                            totalPages: 304, status: .finished, rating: 5)
        let tomorrow = Book(title: "Tomorrow, and Tomorrow, and Tomorrow", author: "Gabrielle Zevin",
                            totalPages: 416, status: .finished, rating: 5)
        let habits = Book(title: "Atomic Habits", author: "James Clear",
                          totalPages: 320, status: .finished, rating: 4)
        let achilles = Book(title: "The Song of Achilles", author: "Madeline Miller",
                            totalPages: 416, status: .wantToRead)
        let klara = Book(title: "Klara and the Sun", author: "Kazuo Ishiguro",
                         totalPages: 320, status: .wantToRead)

        let books = [hailMary, fourthWing, midnight, tomorrow, habits, achilles, klara]
        books.forEach { context.insert($0) }
        midnight.dateFinished = daysAgo(48)
        tomorrow.dateFinished = daysAgo(21)
        habits.dateFinished = daysAgo(9)
        midnight.currentPage = 304
        tomorrow.currentPage = 416
        habits.currentPage = 320

        // 14-Tage-Streak (heute inklusive) + ältere Sessions fürs Jahres-Volumen.
        let pages =   [24, 31, 18, 42, 27, 35, 22, 38, 29, 33, 20, 41, 26, 30]
        let minutes = [35, 45, 25, 60, 40, 50, 30, 55, 42, 48, 28, 58, 38, 44]
        for i in 0..<14 {
            context.insert(ReadingSession(date: daysAgo(i), pagesRead: pages[i],
                                          minutes: minutes[i],
                                          book: i.isMultiple(of: 2) ? hailMary : fourthWing))
        }
        for i in 1...16 {
            context.insert(ReadingSession(date: daysAgo(14 + i * 3), pagesRead: 20 + (i % 5) * 7,
                                          minutes: 30 + (i % 4) * 10,
                                          book: [midnight, tomorrow, habits][i % 3]))
        }
        try? context.save()
    }
}
