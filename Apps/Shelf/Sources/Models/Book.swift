import Foundation
import SwiftData

enum ReadingStatus: String, Codable, CaseIterable, Identifiable {
    case wantToRead
    case reading
    case finished
    var id: String { rawValue }
}

@Model
final class Book {
    var title: String
    var author: String
    var totalPages: Int
    var isbn: String?
    /// Cover als JPEG-Data (lokal, kein Server). Optional.
    @Attribute(.externalStorage) var coverData: Data?
    var statusRaw: String
    var rating: Int            // 0–5
    var dateAdded: Date
    var dateFinished: Date?
    var currentPage: Int

    @Relationship(deleteRule: .cascade, inverse: \ReadingSession.book)
    var sessions: [ReadingSession] = []

    init(
        title: String,
        author: String = "",
        totalPages: Int = 0,
        isbn: String? = nil,
        coverData: Data? = nil,
        status: ReadingStatus = .reading,
        rating: Int = 0,
        dateAdded: Date = .now,
        currentPage: Int = 0
    ) {
        self.title = title
        self.author = author
        self.totalPages = totalPages
        self.isbn = isbn
        self.coverData = coverData
        self.statusRaw = status.rawValue
        self.rating = rating
        self.dateAdded = dateAdded
        self.currentPage = currentPage
    }

    var status: ReadingStatus {
        get { ReadingStatus(rawValue: statusRaw) ?? .reading }
        set { statusRaw = newValue.rawValue }
    }

    var progress: Double {
        guard totalPages > 0 else { return 0 }
        return min(1, Double(currentPage) / Double(totalPages))
    }
}
