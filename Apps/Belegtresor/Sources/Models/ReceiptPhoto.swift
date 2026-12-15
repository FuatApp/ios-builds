import Foundation
import SwiftData

/// Verweis auf ein Beleg-Foto. Die JPEG-Datei liegt unter
/// `<Application Support>/Receipts/<item.id>/<fileName>` (siehe `ReceiptImageStore`).
@Model
final class ReceiptPhoto {
    @Attribute(.unique) var id: UUID
    var fileName: String                      // "<photoID>.jpg" (nur Dateiname, kein Pfad!)
    var createdAt: Date
    var item: PurchaseItem?

    init(id: UUID = UUID(), fileName: String) {
        self.id = id
        self.fileName = fileName
        self.createdAt = .now
    }
}
