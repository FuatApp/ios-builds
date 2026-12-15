import Testing
import Foundation
import SwiftData
@testable import Belegtresor

/// Backup-Roundtrip: Model → Document → JSON → Document → Restore in frischen
/// In-Memory-Container. Foto-Daten laufen über injizierte Loader (kein Dateisystem nötig,
/// außer im Restore-Pfad, der bewusst den echten `ReceiptImageStore` trifft).
/// Alles @MainActor + In-Memory-Container: SwiftData-Relationships brauchen einen Kontext.
@Suite("VaultBackup")
@MainActor
struct VaultBackupTests {

    private func makeContext() throws -> ModelContext {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: PurchaseItem.self, ReceiptPhoto.self,
                                           configurations: config)
        return ModelContext(container)
    }

    /// Legt einen Beispielkauf (optional mit Foto-Datensatz) in einem frischen Kontext an.
    private func makeSample(photoFileName: String? = nil) throws -> (ModelContext, PurchaseItem) {
        let context = try makeContext()
        let item = PurchaseItem(name: "Fernseher", retailer: "Elektro Schmidt",
                                purchaseDate: Date(timeIntervalSince1970: 1_750_000_000),
                                price: Decimal(string: "1299.99")!,
                                category: .electronics,
                                warrantyMonths: 24, extraWarrantyMonths: 12,
                                note: "Mit Wandhalterung",
                                serialNumber: "TV-2026-0815")
        context.insert(item)
        if let photoFileName {
            let photo = ReceiptPhoto(fileName: photoFileName)
            context.insert(photo)
            photo.item = item
        }
        try context.save()
        return (context, item)
    }

    // MARK: - Encode/Decode

    @Test func jsonRoundtripPreservesEverything() throws {
        let (_, item) = try makeSample(photoFileName: "abc.jpg")
        let photoBytes = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x01, 0x02, 0x03])

        let document = VaultBackup.document(items: [item], now: .now) { _, _ in photoBytes }
        let decoded = try VaultBackup.decode(try VaultBackup.encode(document))

        #expect(decoded.version == VaultBackup.currentVersion)
        #expect(decoded.items.count == 1)
        let restored = decoded.items[0]
        #expect(restored.id == item.id)
        #expect(restored.name == "Fernseher")
        #expect(restored.price == "1299.99")           // Decimal-präzise als String
        #expect(restored.warrantyMonths == 24)
        #expect(restored.extraWarrantyMonths == 12)
        #expect(restored.serialNumber == "TV-2026-0815")
        #expect(restored.photos.count == 1)
        #expect(Data(base64Encoded: restored.photos[0].jpegBase64) == photoBytes)
    }

    @Test func missingPhotoFileIsSkippedNotFatal() throws {
        let (_, item) = try makeSample(photoFileName: "weg.jpg")
        let document = VaultBackup.document(items: [item], now: .now) { _, _ in nil }
        #expect(document.items[0].photos.isEmpty)
    }

    @Test func legacyBackupWithoutSerialNumberStillDecodes() throws {
        // Backups vor der Seriennummern-Einführung (Version 1 ohne Feld) müssen weiter laden.
        let json = """
        {"version":1,"exportedAt":"2026-07-01T10:00:00Z","items":[{"id":"11111111-2222-3333-4444-555555555555","name":"Alt","retailer":"","purchaseDate":"2026-01-01T10:00:00Z","price":"10","categoryRaw":"other","warrantyMonths":24,"extraWarrantyMonths":0,"note":"","createdAt":"2026-01-01T10:00:00Z","photos":[]}]}
        """
        let document = try VaultBackup.decode(Data(json.utf8))
        #expect(document.items.count == 1)
        #expect(document.items[0].serialNumber == nil)

        let fresh = try makeContext()
        let result = try VaultBackup.restore(document, into: fresh)
        #expect(result.imported == 1)
        #expect(try fresh.fetch(FetchDescriptor<PurchaseItem>())[0].serialNumber == "")
    }

    @Test func garbageIsUnreadable() {
        #expect(throws: VaultBackup.BackupError.self) {
            try VaultBackup.decode(Data("kein json".utf8))
        }
    }

    @Test func newerVersionIsRejected() throws {
        let document = VaultBackup.Document(version: 99, exportedAt: .now, items: [])
        let data = try VaultBackup.encode(document)
        #expect(throws: VaultBackup.BackupError.self) {
            try VaultBackup.decode(data)
        }
    }

    // MARK: - Restore

    @Test func restoreIntoEmptyContext() throws {
        let (_, source) = try makeSample()
        let document = VaultBackup.document(items: [source], now: .now) { _, _ in nil }

        let fresh = try makeContext()
        let result = try VaultBackup.restore(document, into: fresh)
        #expect(result == VaultBackup.RestoreResult(imported: 1, skipped: 0))

        let items = try fresh.fetch(FetchDescriptor<PurchaseItem>())
        #expect(items.count == 1)
        #expect(items[0].id == source.id)               // ID bleibt erhalten (Idempotenz-Anker)
        #expect(items[0].price == Decimal(string: "1299.99"))
        #expect(items[0].category == .electronics)
    }

    @Test func restoreIsIdempotent() throws {
        let (_, source) = try makeSample()
        let document = VaultBackup.document(items: [source], now: .now) { _, _ in nil }

        let fresh = try makeContext()
        _ = try VaultBackup.restore(document, into: fresh)
        let second = try VaultBackup.restore(document, into: fresh)

        #expect(second == VaultBackup.RestoreResult(imported: 0, skipped: 1))
        #expect(try fresh.fetch(FetchDescriptor<PurchaseItem>()).count == 1)
    }

    @Test func restoreWritesPhotoFileAndRecord() throws {
        let (_, source) = try makeSample(photoFileName: "wieder-da.jpg")
        let bytes = Data([0xFF, 0xD8, 0x11, 0x22])
        let document = VaultBackup.document(items: [source], now: .now) { _, _ in bytes }

        let fresh = try makeContext()
        _ = try VaultBackup.restore(document, into: fresh)
        defer { ReceiptImageStore.deleteAll(itemID: source.id) }   // Test-Hygiene

        let photos = try fresh.fetch(FetchDescriptor<ReceiptPhoto>())
        #expect(photos.count == 1)
        #expect(photos[0].fileName == "wieder-da.jpg")
        #expect(ReceiptImageStore.loadData(itemID: source.id, fileName: "wieder-da.jpg") == bytes)
    }
}
