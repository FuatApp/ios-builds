import Foundation
import SwiftData

/// Ein gebackenes Brot. Foto extern gespeichert (SwiftData `.externalStorage`),
/// beim Speichern auf ≤ 1 MB JPEG verkleinert (siehe `BakePhoto`).
@Model
final class Bake {
    @Attribute(.unique) var id: UUID
    var date: Date
    var title: String
    /// 1–5 Sterne.
    var rating: Int
    /// Krume/Geschmack/Ofentrieb — Freitext.
    var crumbNotes: String?
    @Attribute(.externalStorage) var photoData: Data?
    /// Teig-Hydration in % (optional, kommt u. a. aus dem Rechner-Shortcut).
    var hydrationPercent: Double?
    /// Stabile Zweitsortierung.
    var createdAt: Date
    var starter: Starter?

    init(id: UUID = UUID(),
         date: Date = .now,
         title: String,
         rating: Int = 3,
         crumbNotes: String? = nil,
         photoData: Data? = nil,
         hydrationPercent: Double? = nil,
         createdAt: Date = .now,
         starter: Starter? = nil) {
        self.id = id
        self.date = date
        self.title = title
        self.rating = rating
        self.crumbNotes = crumbNotes
        self.photoData = photoData
        self.hydrationPercent = hydrationPercent
        self.createdAt = createdAt
        self.starter = starter
    }
}
