import Foundation
import SwiftData

/// Voll-Backup des Tresors als EINE Datei: alle Einträge + alle Beleg-Fotos (Base64-JPEG).
/// Der Grund: Belege leben nur auf diesem Gerät — App löschen oder "als neues iPhone
/// einrichten" hieß bisher Totalverlust. Bewusst NICHT Pro-gegated: Datensicherheit ist
/// Kernversprechen ("Tresor"), keine Abo-Mehrwert-Schicht.
///
/// Format: JSON, `version` für spätere Migrationen; Preis als String (Decimal-präzise),
/// Daten als ISO-8601. Import ist idempotent — vorhandene IDs werden übersprungen.
enum VaultBackup {

    static let currentVersion = 1

    // MARK: - DTOs (Codable, testbar ohne SwiftData)

    struct Document: Codable, Equatable {
        var version: Int
        var exportedAt: Date
        var items: [Item]
    }

    struct Item: Codable, Equatable {
        var id: UUID
        var name: String
        var retailer: String
        var purchaseDate: Date
        var price: String                     // Decimal als String — JSON-Double würde runden
        var categoryRaw: String
        var warrantyMonths: Int
        var extraWarrantyMonths: Int
        var note: String
        // Optional (Backups vor der Seriennummern-Einführung haben das Feld nicht) —
        // Version bleibt deshalb 1, alte Dateien decodieren weiter.
        var serialNumber: String?
        var createdAt: Date
        var photos: [Photo]
    }

    struct Photo: Codable, Equatable {
        var id: UUID
        var fileName: String
        var createdAt: Date
        var jpegBase64: String
    }

    enum BackupError: Error {
        case unreadable
        case unsupportedVersion(Int)
    }

    // MARK: - Export

    /// Baut das Dokument aus den Models. `photoData` ist injizierbar (Tests ohne Dateisystem);
    /// fehlende Foto-Dateien werden still ausgelassen — ein kaputtes Foto darf das Backup
    /// der übrigen Belege nicht verhindern.
    static func document(items: [PurchaseItem], now: Date = .now,
                         photoData: (UUID, String) -> Data? = ReceiptImageStore.loadData) -> Document {
        let dtoItems = items.map { item in
            Item(
                id: item.id,
                name: item.name,
                retailer: item.retailer,
                purchaseDate: item.purchaseDate,
                price: NSDecimalNumber(decimal: item.price).stringValue,
                categoryRaw: item.categoryRaw,
                warrantyMonths: item.warrantyMonths,
                extraWarrantyMonths: item.extraWarrantyMonths,
                note: item.note,
                serialNumber: item.serialNumber,
                createdAt: item.createdAt,
                photos: item.photos.sorted { $0.createdAt < $1.createdAt }.compactMap { photo in
                    guard let data = photoData(item.id, photo.fileName) else { return nil }
                    return Photo(id: photo.id, fileName: photo.fileName,
                                 createdAt: photo.createdAt,
                                 jpegBase64: data.base64EncodedString())
                }
            )
        }
        return Document(version: currentVersion, exportedAt: now, items: dtoItems)
    }

    static func encode(_ document: Document) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(document)
    }

    static func decode(_ data: Data) throws -> Document {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let document = try? decoder.decode(Document.self, from: data) else {
            throw BackupError.unreadable
        }
        guard document.version <= currentVersion else {
            throw BackupError.unsupportedVersion(document.version)
        }
        return document
    }

    /// z. B. "Belegtresor-Backup-2026-07-14.json"
    static func fileName(now: Date = .now, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: now)
        return String(format: "Belegtresor-Backup-%04d-%02d-%02d.json",
                      c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    // MARK: - Restore

    struct RestoreResult: Equatable {
        var imported = 0
        var skipped = 0
    }

    /// Merge-Import: Einträge, deren ID schon existiert, werden übersprungen (idempotent —
    /// ein doppelt eingespieltes Backup dupliziert nichts). Foto-Dateien landen wieder im
    /// `ReceiptImageStore`-Pfad; unlesbare Base64-Blöcke werden ausgelassen statt zu scheitern.
    @MainActor
    static func restore(_ document: Document, into context: ModelContext) throws -> RestoreResult {
        let existingIDs = Set((try context.fetch(FetchDescriptor<PurchaseItem>())).map(\.id))
        var result = RestoreResult()

        for dto in document.items {
            if existingIDs.contains(dto.id) {
                result.skipped += 1
                continue
            }
            let item = PurchaseItem(
                name: dto.name,
                retailer: dto.retailer,
                purchaseDate: dto.purchaseDate,
                price: Decimal(string: dto.price, locale: Locale(identifier: "en_US_POSIX")) ?? 0,
                category: PurchaseCategory(rawValue: dto.categoryRaw) ?? .other,
                warrantyMonths: dto.warrantyMonths,
                extraWarrantyMonths: dto.extraWarrantyMonths,
                note: dto.note,
                serialNumber: dto.serialNumber ?? ""
            )
            item.id = dto.id
            item.createdAt = dto.createdAt
            context.insert(item)

            for photoDTO in dto.photos {
                guard let data = Data(base64Encoded: photoDTO.jpegBase64),
                      (try? ReceiptImageStore.saveData(data, itemID: dto.id,
                                                       fileName: photoDTO.fileName)) != nil
                else { continue }
                let photo = ReceiptPhoto(id: photoDTO.id, fileName: photoDTO.fileName)
                photo.createdAt = photoDTO.createdAt
                photo.item = item
                context.insert(photo)
            }
            result.imported += 1
        }

        try context.save()
        return result
    }
}
