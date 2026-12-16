import Foundation
import SwiftData
import WidgetKit

/// App-seitig: liest die aktuellen Daten aus SwiftData, schreibt die Widget-Zusammenfassung in den
/// geteilten App-Group-Store und stößt ein Widget-Reload an. (Nur App-Target.)
enum WidgetBridge {
    @MainActor
    static func refresh(_ context: ModelContext) {
        let books = (try? context.fetch(FetchDescriptor<Book>())) ?? []
        let sessions = (try? context.fetch(FetchDescriptor<ReadingSession>())) ?? []
        let stats = ReadingStats(books: books, sessions: sessions)

        let current = books.first { $0.status == .reading }
        let data = WidgetData(
            streak: stats.currentStreak,
            booksThisYear: stats.booksFinishedThisYear.count,
            pagesThisYear: stats.pagesReadThisYear,
            currentBookTitle: current?.title,
            currentBookProgress: current?.progress ?? 0
        )
        SharedStore.save(data)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
