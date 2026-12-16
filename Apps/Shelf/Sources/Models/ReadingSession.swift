import Foundation
import SwiftData

@Model
final class ReadingSession {
    var date: Date
    var pagesRead: Int
    var minutes: Int
    var book: Book?

    init(date: Date = .now, pagesRead: Int = 0, minutes: Int = 0, book: Book? = nil) {
        self.date = date
        self.pagesRead = pagesRead
        self.minutes = minutes
        self.book = book
    }
}
