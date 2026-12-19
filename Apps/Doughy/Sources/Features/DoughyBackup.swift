import Foundation
import SwiftData

/// Voll-Backup als EINE JSON-Datei: Starter (inkl. Fütterungen) + Brote inkl. Fotos
/// (Base64-JPEG, optional exkludierbar). Bewusst FREE — Datensicherheit ist bei einer
/// No-Cloud-App das Vertrauensversprechen, keine Abo-Schicht (Muster: FangbuchBackup).
///
/// Format: JSON, `version` für spätere Migrationen, Daten als ISO-8601.
/// Import ist idempotent — vorhandene IDs werden übersprungen.
enum DoughyBackup {

    static let currentVersion = 1

    // MARK: - DTOs (Codable, testbar ohne SwiftData)

    struct Document: Codable, Equatable {
        var version: Int
        var exportedAt: Date
        var starters: [StarterDTO]
        var bakes: [BakeDTO]
    }

    struct StarterDTO: Codable, Equatable {
        var id: UUID
        var name: String
        var createdAt: Date
        var flourKindRaw: String
        var locationRaw: String
        var feedIntervalHours: Int
        var lastFedAt: Date
        var jarStyleRaw: String
        var accessoryRaw: String
        var notes: String?
        var isArchived: Bool
        // Optional (Backups älterer Versionen haben die Felder nicht).
        var customCounterInterval: Int?
        var customFridgeInterval: Int?
        var feedings: [FeedingDTO]
    }

    struct FeedingDTO: Codable, Equatable {
        var id: UUID
        var date: Date
        var ratioStarter: Int
        var ratioFlour: Int
        var ratioWater: Int
        var flourKindRaw: String
        var note: String?
        var riseObserved: Bool
    }

    struct BakeDTO: Codable, Equatable {
        var id: UUID
        var date: Date
        var title: String
        var rating: Int
        var crumbNotes: String?
        var photoJpegBase64: String?
        var hydrationPercent: Double?
        var createdAt: Date
        var starterID: UUID?
    }

    enum BackupError: Error {
        case unreadable
        case unsupportedVersion(Int)
    }

    // MARK: - Export

    /// Baut das Dokument aus den Models (rein lesend).
    /// `includePhotos: false` lässt Brot-Fotos weg (kleine Datei fürs Verschicken).
    static func document(starters: [Starter], bakes: [Bake],
                         includePhotos: Bool = true, now: Date = .now) -> Document {
        let starterDTOs = starters
            .sorted { $0.createdAt < $1.createdAt }
            .map { starter in
                StarterDTO(id: starter.id,
                           name: starter.name,
                           createdAt: starter.createdAt,
                           flourKindRaw: starter.flourKindRaw,
                           locationRaw: starter.locationRaw,
                           feedIntervalHours: starter.feedIntervalHours,
                           lastFedAt: starter.lastFedAt,
                           jarStyleRaw: starter.jarStyleRaw,
                           accessoryRaw: starter.accessoryRaw,
                           notes: starter.notes,
                           isArchived: starter.isArchived,
                           customCounterInterval: starter.customCounterInterval,
                           customFridgeInterval: starter.customFridgeInterval,
                           feedings: starter.feedings
                               .sorted { $0.date < $1.date }
                               .map { feeding in
                                   FeedingDTO(id: feeding.id,
                                              date: feeding.date,
                                              ratioStarter: feeding.ratioStarter,
                                              ratioFlour: feeding.ratioFlour,
                                              ratioWater: feeding.ratioWater,
                                              flourKindRaw: feeding.flourKindRaw,
                                              note: feeding.note,
                                              riseObserved: feeding.riseObserved)
                               })
            }
        let bakeDTOs = bakes
            .sorted { $0.date < $1.date }
            .map { bake in
                BakeDTO(id: bake.id,
                        date: bake.date,
                        title: bake.title,
                        rating: bake.rating,
                        crumbNotes: bake.crumbNotes,
                        photoJpegBase64: includePhotos
                            ? bake.photoData?.base64EncodedString() : nil,
                        hydrationPercent: bake.hydrationPercent,
                        createdAt: bake.createdAt,
                        starterID: bake.starter?.id)
            }
        return Document(version: currentVersion, exportedAt: now,
                        starters: starterDTOs, bakes: bakeDTOs)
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

    /// z. B. „Doughy-Backup-2026-08-11.json".
    static func fileName(now: Date = .now, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: now)
        return String(format: "Doughy-Backup-%04d-%02d-%02d.json",
                      c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    // MARK: - Restore

    struct RestoreResult: Equatable {
        var imported = 0
        var skipped = 0
    }

    /// Merge-Import: Objekte, deren ID schon existiert, werden übersprungen (idempotent).
    /// Reihenfolge: Starter (+Fütterungen) → Brote. Brote mit unbekannter Starter-ID
    /// werden OHNE Starter importiert statt verloren zu gehen (Daten > Verknüpfung).
    @MainActor
    static func restore(_ document: Document, into context: ModelContext) throws -> RestoreResult {
        var result = RestoreResult()

        // ----- Starter -----
        var startersByID: [UUID: Starter] = [:]
        for starter in try context.fetch(FetchDescriptor<Starter>()) {
            startersByID[starter.id] = starter
        }
        var existingFeedingIDs = Set(try context.fetch(FetchDescriptor<Feeding>()).map(\.id))
        for dto in document.starters {
            if let existing = startersByID[dto.id] {
                result.skipped += 1
                // Fütterungen trotzdem mergen (Backup kann neuere tragen).
                restoreFeedings(dto.feedings, into: existing,
                                existingFeedingIDs: &existingFeedingIDs,
                                context: context, result: &result)
                continue
            }
            let starter = Starter(id: dto.id,
                                  name: dto.name,
                                  createdAt: dto.createdAt,
                                  flourKind: FlourKind(rawValue: dto.flourKindRaw) ?? .other,
                                  location: StarterLocation(rawValue: dto.locationRaw) ?? .counter,
                                  feedIntervalHours: dto.feedIntervalHours,
                                  lastFedAt: dto.lastFedAt,
                                  jarStyle: JarStyle(rawValue: dto.jarStyleRaw) ?? .classic,
                                  accessory: Accessory(rawValue: dto.accessoryRaw) ?? .none,
                                  notes: dto.notes,
                                  isArchived: dto.isArchived)
            starter.customCounterInterval = dto.customCounterInterval
            starter.customFridgeInterval = dto.customFridgeInterval
            context.insert(starter)
            startersByID[dto.id] = starter
            result.imported += 1
            restoreFeedings(dto.feedings, into: starter,
                            existingFeedingIDs: &existingFeedingIDs,
                            context: context, result: &result)
        }

        // ----- Brote -----
        let existingBakeIDs = Set(try context.fetch(FetchDescriptor<Bake>()).map(\.id))
        for dto in document.bakes {
            if existingBakeIDs.contains(dto.id) {
                result.skipped += 1
                continue
            }
            let bake = Bake(id: dto.id,
                            date: dto.date,
                            title: dto.title,
                            rating: dto.rating,
                            crumbNotes: dto.crumbNotes,
                            photoData: dto.photoJpegBase64.flatMap { Data(base64Encoded: $0) },
                            hydrationPercent: dto.hydrationPercent,
                            createdAt: dto.createdAt,
                            starter: dto.starterID.flatMap { startersByID[$0] })
            context.insert(bake)
            result.imported += 1
        }

        try context.save()
        return result
    }

    @MainActor
    private static func restoreFeedings(_ feedings: [FeedingDTO], into starter: Starter,
                                        existingFeedingIDs: inout Set<UUID>,
                                        context: ModelContext,
                                        result: inout RestoreResult) {
        for dto in feedings {
            if existingFeedingIDs.contains(dto.id) {
                result.skipped += 1
                continue
            }
            let feeding = Feeding(id: dto.id,
                                  date: dto.date,
                                  ratioStarter: dto.ratioStarter,
                                  ratioFlour: dto.ratioFlour,
                                  ratioWater: dto.ratioWater,
                                  flourKind: FlourKind(rawValue: dto.flourKindRaw) ?? .other,
                                  note: dto.note,
                                  riseObserved: dto.riseObserved,
                                  starter: starter)
            context.insert(feeding)
            existingFeedingIDs.insert(dto.id)
            result.imported += 1
        }
    }
}
