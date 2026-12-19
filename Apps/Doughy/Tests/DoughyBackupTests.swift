import Testing
import Foundation
import SwiftData
@testable import Doughy

// Backup-Roundtrip Model → Document → JSON → Document → Restore.
// Konventions-Muster: EIN geteilter In-Memory-Container (nie einer pro Test — signal
// trap), @Suite(.serialized), Cleanup am Testanfang per Einzel-Delete (Batch-Delete-Falle),
// KEINE exakten Double-Vergleiche.

@MainActor
private enum TestStore {
    static let container: ModelContainer = {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        do {
            return try ModelContainer(for: Starter.self, Feeding.self, Bake.self,
                                      configurations: config)
        } catch {
            fatalError("In-Memory-Container nicht erstellbar: \(error)")
        }
    }()

    static var context: ModelContext { container.mainContext }

    /// Reihenfolge beachtet die Relationships: Brote → Fütterungen → Starter.
    /// Bewusst Einzel-Deletes statt Batch-Delete (Konventions-Falle).
    static func wipe() throws {
        let ctx = context
        for bake in try ctx.fetch(FetchDescriptor<Bake>()) { ctx.delete(bake) }
        for feeding in try ctx.fetch(FetchDescriptor<Feeding>()) { ctx.delete(feeding) }
        for starter in try ctx.fetch(FetchDescriptor<Starter>()) { ctx.delete(starter) }
        try ctx.save()
    }
}

@Suite("DoughyBackup", .serialized)
@MainActor
struct DoughyBackupTests {

    private let cal: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    /// Legt eine kleine, voll verknüpfte Beispielwelt im geteilten Container an.
    private func makeSample() throws -> (starter: Starter, feeding: Feeding, bake: Bake) {
        let context = TestStore.context
        let starter = Starter(name: "Herbert",
                              createdAt: date(2024, 5, 14),
                              flourKind: .rye,
                              location: .counter,
                              feedIntervalHours: 24,
                              lastFedAt: date(2026, 8, 10, hour: 8),
                              jarStyle: .cloth,
                              accessory: .partyHat,
                              notes: "Riecht nach Apfel")
        context.insert(starter)
        let feeding = Feeding(date: date(2026, 8, 10, hour: 8),
                              ratioStarter: 1, ratioFlour: 5, ratioWater: 5,
                              flourKind: .rye, note: "Extra aktiv",
                              riseObserved: true, starter: starter)
        context.insert(feeding)
        let bake = Bake(date: date(2026, 8, 9, hour: 17),
                        title: "Country Loaf",
                        rating: 5,
                        crumbNotes: "Offene Krume",
                        photoData: Data([0xFF, 0xD8, 0x01, 0x02]),
                        hydrationPercent: 75,
                        createdAt: date(2026, 8, 9, hour: 17),
                        starter: starter)
        context.insert(bake)
        try context.save()
        return (starter, feeding, bake)
    }

    // MARK: - Encode/Decode

    @Test func jsonRoundtripPreservesEverything() throws {
        try TestStore.wipe()
        let (starter, feeding, bake) = try makeSample()

        // Sekundengenaues `now`: ISO-8601 kodiert keine Subsekunden — sonst scheiterte
        // `decoded == document` an `exportedAt`.
        let document = DoughyBackup.document(starters: [starter], bakes: [bake],
                                             now: date(2026, 8, 11))
        let decoded = try DoughyBackup.decode(try DoughyBackup.encode(document))

        #expect(decoded.version == DoughyBackup.currentVersion)
        #expect(decoded == document)
        #expect(decoded.starters.count == 1)
        #expect(decoded.starters[0].feedings.count == 1)
        #expect(decoded.starters[0].feedings[0].id == feeding.id)
        #expect(decoded.starters[0].accessoryRaw == "partyHat")
        #expect(decoded.bakes[0].starterID == starter.id)
        #expect(decoded.bakes[0].photoJpegBase64
                == Data([0xFF, 0xD8, 0x01, 0x02]).base64EncodedString())
    }

    @Test func photosCanBeExcluded() throws {
        try TestStore.wipe()
        let (starter, _, bake) = try makeSample()
        let document = DoughyBackup.document(starters: [starter], bakes: [bake],
                                             includePhotos: false, now: date(2026, 8, 11))
        #expect(document.bakes[0].photoJpegBase64 == nil)
        #expect(document.bakes[0].title == "Country Loaf")
    }

    @Test func garbageIsUnreadable() {
        #expect(throws: DoughyBackup.BackupError.self) {
            try DoughyBackup.decode(Data("kein json".utf8))
        }
    }

    @Test func newerVersionIsRejected() throws {
        let document = DoughyBackup.Document(version: 99, exportedAt: .now,
                                             starters: [], bakes: [])
        let data = try DoughyBackup.encode(document)
        #expect(throws: DoughyBackup.BackupError.self) {
            try DoughyBackup.decode(data)
        }
    }

    @Test func fileNameContainsDate() {
        let name = DoughyBackup.fileName(now: date(2026, 8, 11), calendar: cal)
        #expect(name == "Doughy-Backup-2026-08-11.json")
    }

    // MARK: - Restore (Roundtrip in den geleerten Container)

    @Test func restoreRebuildsWorldWithLinks() throws {
        try TestStore.wipe()
        let (starter, feeding, bake) = try makeSample()
        let document = DoughyBackup.document(starters: [starter], bakes: [bake], now: .now)
        let starterID = starter.id
        let feedingID = feeding.id
        let bakeID = bake.id

        // Welt löschen und aus dem Backup wiederherstellen.
        try TestStore.wipe()
        let result = try DoughyBackup.restore(document, into: TestStore.context)
        // 1 Starter + 1 Fütterung + 1 Brot.
        #expect(result == DoughyBackup.RestoreResult(imported: 3, skipped: 0))

        let starters = try TestStore.context.fetch(FetchDescriptor<Starter>())
        #expect(starters.count == 1)
        #expect(starters[0].id == starterID)
        #expect(starters[0].feedings.count == 1)
        #expect(starters[0].feedings[0].id == feedingID)
        #expect(starters[0].jarStyle == .cloth)
        #expect(starters[0].location == .counter)

        let bakes = try TestStore.context.fetch(FetchDescriptor<Bake>())
        #expect(bakes.count == 1)
        #expect(bakes[0].id == bakeID)
        #expect(bakes[0].starter?.id == starterID)
        #expect(bakes[0].photoData == Data([0xFF, 0xD8, 0x01, 0x02]))
        // Kein exakter Double-Vergleich (Konvention).
        #expect(abs((bakes[0].hydrationPercent ?? 0) - 75) < 0.01)
    }

    @Test func restoreIsIdempotent() throws {
        try TestStore.wipe()
        let (starter, _, bake) = try makeSample()
        let document = DoughyBackup.document(starters: [starter], bakes: [bake], now: .now)

        // Direkt in den vollen Container einspielen: alles wird übersprungen.
        let result = try DoughyBackup.restore(document, into: TestStore.context)
        #expect(result.imported == 0)
        #expect(result.skipped == 3)
        #expect(try TestStore.context.fetch(FetchDescriptor<Starter>()).count == 1)
        #expect(try TestStore.context.fetch(FetchDescriptor<Feeding>()).count == 1)
        #expect(try TestStore.context.fetch(FetchDescriptor<Bake>()).count == 1)
    }

    @Test func unknownStarterIDImportsBakeWithoutStarter() throws {
        try TestStore.wipe()
        let document = DoughyBackup.Document(
            version: 1, exportedAt: .now, starters: [],
            bakes: [DoughyBackup.BakeDTO(
                id: UUID(), date: date(2026, 6, 1), title: "Waisenbrot",
                rating: 4, crumbNotes: nil, photoJpegBase64: nil,
                hydrationPercent: nil, createdAt: date(2026, 6, 1),
                starterID: UUID())])   // Starter-ID existiert nicht
        let result = try DoughyBackup.restore(document, into: TestStore.context)
        #expect(result.imported == 1)
        let bakes = try TestStore.context.fetch(FetchDescriptor<Bake>())
        #expect(bakes.count == 1)
        #expect(bakes[0].starter == nil)   // Daten > Verknüpfung: nicht verloren
    }

    @Test func unknownEnumRawValuesFallBackSafely() throws {
        try TestStore.wipe()
        // Backup aus einer künftigen Version mit unbekannter Mehlsorte/Glas-Optik.
        let document = DoughyBackup.Document(
            version: 1, exportedAt: .now,
            starters: [DoughyBackup.StarterDTO(
                id: UUID(), name: "Futura", createdAt: date(2026, 1, 1),
                flourKindRaw: "quinoa", locationRaw: "balcony",
                feedIntervalHours: 24, lastFedAt: date(2026, 8, 10),
                jarStyleRaw: "hologram", accessoryRaw: "monocle",
                notes: nil, isArchived: false, feedings: [])],
            bakes: [])
        _ = try DoughyBackup.restore(document, into: TestStore.context)
        let starters = try TestStore.context.fetch(FetchDescriptor<Starter>())
        #expect(starters[0].flourKind == .other)
        #expect(starters[0].location == .counter)
        #expect(starters[0].jarStyle == .classic)
        #expect(starters[0].accessory == .none)
    }
}
