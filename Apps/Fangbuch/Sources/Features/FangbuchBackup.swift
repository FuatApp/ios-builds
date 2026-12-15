import Foundation
import SwiftData

/// Voll-Backup als EINE JSON-Datei (B5): Gewässer (inkl. strukturierter Regeln),
/// Ausflüge und Fänge inkl. Fotos (Base64-JPEG). Bewusst FREE — Datensicherheit ist
/// bei einer No-Cloud-App das Vertrauensversprechen („was ist bei Handywechsel?"),
/// keine Abo-Schicht (Muster: Belegtresor VaultBackup).
///
/// Format: JSON, `version` für spätere Migrationen, Daten als ISO-8601.
/// Import ist idempotent — vorhandene IDs werden übersprungen.
enum FangbuchBackup {

    static let currentVersion = 1

    // MARK: - DTOs (Codable, testbar ohne SwiftData)

    struct Document: Codable, Equatable {
        var version: Int
        var exportedAt: Date
        var waters: [WaterDTO]
        var trips: [TripDTO]
        var catches: [CatchDTO]
    }

    struct WaterDTO: Codable, Equatable {
        var id: UUID
        var name: String
        var rulesNotes: String?
        var notes: String?
        var createdAt: Date
        var speciesRules: [RuleDTO]
    }

    struct RuleDTO: Codable, Equatable {
        var id: UUID
        var speciesName: String
        var minLengthCm: Double?
        var closedFromMonth: Int?
        var closedFromDay: Int?
        var closedToMonth: Int?
        var closedToDay: Int?
        var note: String?
        var createdAt: Date
    }

    struct TripDTO: Codable, Equatable {
        var id: UUID
        var date: Date
        var durationMinutes: Int?
        var notes: String?
        var createdAt: Date
        var waterID: UUID?
    }

    struct CatchDTO: Codable, Equatable {
        var id: UUID
        var speciesName: String
        var count: Int
        var date: Date
        var lengthCm: Double?
        var weightGrams: Int?
        var bait: String?
        var notes: String?
        var photoJpegBase64: String?
        var weatherRaw: String?
        var airTempCelsius: Int?
        var createdAt: Date
        var waterID: UUID?
        var tripID: UUID?
    }

    enum BackupError: Error {
        case unreadable
        case unsupportedVersion(Int)
    }

    // MARK: - Export

    /// Baut das Dokument aus den Models (rein lesend).
    static func document(waters: [Water], trips: [Trip], catches: [Catch],
                         now: Date = .now) -> Document {
        let waterDTOs = waters
            .sorted { $0.createdAt < $1.createdAt }
            .map { water in
                WaterDTO(id: water.id,
                         name: water.name,
                         rulesNotes: water.rulesNotes,
                         notes: water.notes,
                         createdAt: water.createdAt,
                         speciesRules: water.speciesRules
                             .sorted { $0.createdAt < $1.createdAt }
                             .map { rule in
                                 RuleDTO(id: rule.id,
                                         speciesName: rule.speciesName,
                                         minLengthCm: rule.minLengthCm,
                                         closedFromMonth: rule.closedFromMonth,
                                         closedFromDay: rule.closedFromDay,
                                         closedToMonth: rule.closedToMonth,
                                         closedToDay: rule.closedToDay,
                                         note: rule.note,
                                         createdAt: rule.createdAt)
                             })
            }
        let tripDTOs = trips
            .sorted { $0.date < $1.date }
            .map { trip in
                TripDTO(id: trip.id,
                        date: trip.date,
                        durationMinutes: trip.durationMinutes,
                        notes: trip.notes,
                        createdAt: trip.createdAt,
                        waterID: trip.water?.id)
            }
        let catchDTOs = catches
            .sorted { $0.date < $1.date }
            .map { entry in
                CatchDTO(id: entry.id,
                         speciesName: entry.speciesName,
                         count: entry.count,
                         date: entry.date,
                         lengthCm: entry.lengthCm,
                         weightGrams: entry.weightGrams,
                         bait: entry.bait,
                         notes: entry.notes,
                         photoJpegBase64: entry.photoData?.base64EncodedString(),
                         weatherRaw: entry.weatherRaw,
                         airTempCelsius: entry.airTempCelsius,
                         createdAt: entry.createdAt,
                         waterID: entry.water?.id,
                         tripID: entry.trip?.id)
            }
        return Document(version: currentVersion, exportedAt: now,
                        waters: waterDTOs, trips: tripDTOs, catches: catchDTOs)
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

    /// z. B. „Fangbuch-Backup-2026-07-26.json".
    static func fileName(now: Date = .now, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: now)
        return String(format: "Fangbuch-Backup-%04d-%02d-%02d.json",
                      c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    // MARK: - Restore

    struct RestoreResult: Equatable {
        var imported = 0
        var skipped = 0
    }

    /// Merge-Import: Objekte, deren ID schon existiert, werden übersprungen (idempotent).
    /// Reihenfolge: Gewässer (+Regeln) → Ausflüge → Fänge; Referenzen laufen über IDs.
    /// Fänge/Trips mit unbekannter Gewässer-ID werden OHNE Gewässer importiert statt
    /// verloren zu gehen (Daten > Verknüpfung).
    @MainActor
    static func restore(_ document: Document, into context: ModelContext) throws -> RestoreResult {
        var result = RestoreResult()

        // ----- Gewässer -----
        var watersByID: [UUID: Water] = [:]
        for water in try context.fetch(FetchDescriptor<Water>()) {
            watersByID[water.id] = water
        }
        var existingRuleIDs = Set(try context.fetch(FetchDescriptor<SpeciesRule>()).map(\.id))
        for dto in document.waters {
            if let existing = watersByID[dto.id] {
                result.skipped += 1
                // Regeln des Gewässers trotzdem mergen (Backup kann neuere Regeln tragen).
                restoreRules(dto.speciesRules, into: existing,
                             existingRuleIDs: &existingRuleIDs,
                             context: context, result: &result)
                continue
            }
            let water = Water(id: dto.id, name: dto.name, rulesNotes: dto.rulesNotes,
                              notes: dto.notes, createdAt: dto.createdAt)
            context.insert(water)
            watersByID[dto.id] = water
            result.imported += 1
            restoreRules(dto.speciesRules, into: water,
                         existingRuleIDs: &existingRuleIDs,
                         context: context, result: &result)
        }

        // ----- Ausflüge -----
        var tripsByID: [UUID: Trip] = [:]
        for trip in try context.fetch(FetchDescriptor<Trip>()) {
            tripsByID[trip.id] = trip
        }
        for dto in document.trips {
            if tripsByID[dto.id] != nil {
                result.skipped += 1
                continue
            }
            let trip = Trip(id: dto.id, date: dto.date,
                            durationMinutes: dto.durationMinutes, notes: dto.notes,
                            createdAt: dto.createdAt,
                            water: dto.waterID.flatMap { watersByID[$0] })
            context.insert(trip)
            tripsByID[dto.id] = trip
            result.imported += 1
        }

        // ----- Fänge -----
        let existingCatchIDs = Set(try context.fetch(FetchDescriptor<Catch>()).map(\.id))
        for dto in document.catches {
            if existingCatchIDs.contains(dto.id) {
                result.skipped += 1
                continue
            }
            let entry = Catch(id: dto.id,
                              speciesName: dto.speciesName,
                              count: dto.count,
                              date: dto.date,
                              lengthCm: dto.lengthCm,
                              weightGrams: dto.weightGrams,
                              bait: dto.bait,
                              notes: dto.notes,
                              photoData: dto.photoJpegBase64.flatMap {
                                  Data(base64Encoded: $0)
                              },
                              weatherRaw: dto.weatherRaw,
                              airTempCelsius: dto.airTempCelsius,
                              createdAt: dto.createdAt,
                              water: dto.waterID.flatMap { watersByID[$0] },
                              trip: dto.tripID.flatMap { tripsByID[$0] })
            context.insert(entry)
            result.imported += 1
        }

        try context.save()
        return result
    }

    @MainActor
    private static func restoreRules(_ rules: [RuleDTO], into water: Water,
                                     existingRuleIDs: inout Set<UUID>,
                                     context: ModelContext,
                                     result: inout RestoreResult) {
        for dto in rules {
            if existingRuleIDs.contains(dto.id) {
                result.skipped += 1
                continue
            }
            let rule = SpeciesRule(id: dto.id,
                                   speciesName: dto.speciesName,
                                   minLengthCm: dto.minLengthCm,
                                   closedFromMonth: dto.closedFromMonth,
                                   closedFromDay: dto.closedFromDay,
                                   closedToMonth: dto.closedToMonth,
                                   closedToDay: dto.closedToDay,
                                   note: dto.note,
                                   createdAt: dto.createdAt,
                                   water: water)
            context.insert(rule)
            existingRuleIDs.insert(dto.id)
            result.imported += 1
        }
    }
}
