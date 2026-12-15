import Testing
import Foundation
import SwiftData
@testable import Fangbuch

// B5: Backup-Roundtrip Model → Document → JSON → Document → Restore.
// Konventions-Muster: EIN geteilter In-Memory-Container (nie einer pro Test — signal
// trap), @Suite(.serialized), Cleanup am Testanfang per Einzel-Delete (Batch-Delete-Falle).

@MainActor
private enum TestStore {
    static let container: ModelContainer = {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        do {
            return try ModelContainer(for: Catch.self, Water.self, Trip.self,
                                      SpeciesRule.self, configurations: config)
        } catch {
            fatalError("In-Memory-Container nicht erstellbar: \(error)")
        }
    }()

    static var context: ModelContext { container.mainContext }

    /// Reihenfolge beachtet die Relationships: Fänge → Trips → Regeln → Gewässer.
    /// Bewusst Einzel-Deletes statt Batch-Delete (Konventions-Falle).
    static func wipe() throws {
        let ctx = context
        for entry in try ctx.fetch(FetchDescriptor<Catch>()) { ctx.delete(entry) }
        for trip in try ctx.fetch(FetchDescriptor<Trip>()) { ctx.delete(trip) }
        for rule in try ctx.fetch(FetchDescriptor<SpeciesRule>()) { ctx.delete(rule) }
        for water in try ctx.fetch(FetchDescriptor<Water>()) { ctx.delete(water) }
        try ctx.save()
    }
}

@Suite("FangbuchBackup", .serialized)
@MainActor
struct FangbuchBackupTests {

    private let cal: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    /// Legt eine kleine, voll verknüpfte Beispielwelt im geteilten Container an.
    private func makeSample() throws -> (water: Water, trip: Trip, entry: Catch) {
        let context = TestStore.context
        let water = Water(name: "Vereinssee", rulesNotes: "Nachtangeln nur Fr/Sa",
                          createdAt: date(2026, 1, 1))
        context.insert(water)
        let rule = SpeciesRule(speciesName: "Hecht", minLengthCm: 50,
                               closedFromMonth: 2, closedFromDay: 15,
                               closedToMonth: 4, closedToDay: 30,
                               createdAt: date(2026, 1, 2), water: water)
        context.insert(rule)
        let trip = Trip(date: date(2026, 5, 14, hour: 6), durationMinutes: 240,
                        notes: "Morgenansitz", createdAt: date(2026, 5, 14), water: water)
        context.insert(trip)
        let entry = Catch(speciesName: "Hecht", count: 1, date: date(2026, 5, 14, hour: 8),
                          lengthCm: 84.0, weightGrams: 5_200, bait: "Gummifisch",
                          notes: "Am Schilf", photoData: Data([0xFF, 0xD8, 0x01, 0x02]),
                          weatherRaw: "rain", airTempCelsius: 9,
                          createdAt: date(2026, 5, 14), water: water, trip: trip)
        context.insert(entry)
        try context.save()
        return (water, trip, entry)
    }

    // MARK: - Encode/Decode

    @Test func jsonRoundtripPreservesEverything() throws {
        try TestStore.wipe()
        let (water, trip, entry) = try makeSample()

        // Sekundengenaues `now`: ISO-8601 kodiert keine Subsekunden — sonst wäre
        // `decoded == document` an `exportedAt` gescheitert.
        let document = FangbuchBackup.document(waters: [water], trips: [trip],
                                               catches: [entry], now: date(2026, 7, 26))
        let decoded = try FangbuchBackup.decode(try FangbuchBackup.encode(document))

        #expect(decoded.version == FangbuchBackup.currentVersion)
        #expect(decoded == document)
        #expect(decoded.waters.count == 1)
        #expect(decoded.waters[0].speciesRules.count == 1)
        #expect(decoded.waters[0].speciesRules[0].minLengthCm == 50)
        #expect(decoded.trips[0].waterID == water.id)
        #expect(decoded.catches[0].tripID == trip.id)
        #expect(decoded.catches[0].photoJpegBase64
                == Data([0xFF, 0xD8, 0x01, 0x02]).base64EncodedString())
    }

    @Test func garbageIsUnreadable() {
        #expect(throws: FangbuchBackup.BackupError.self) {
            try FangbuchBackup.decode(Data("kein json".utf8))
        }
    }

    @Test func newerVersionIsRejected() throws {
        let document = FangbuchBackup.Document(version: 99, exportedAt: .now,
                                               waters: [], trips: [], catches: [])
        let data = try FangbuchBackup.encode(document)
        #expect(throws: FangbuchBackup.BackupError.self) {
            try FangbuchBackup.decode(data)
        }
    }

    @Test func fileNameContainsDate() {
        let name = FangbuchBackup.fileName(now: date(2026, 7, 26), calendar: cal)
        #expect(name == "Fangbuch-Backup-2026-07-26.json")
    }

    // MARK: - Restore (Roundtrip in den geleerten Container)

    @Test func restoreRebuildsWorldWithLinks() throws {
        try TestStore.wipe()
        let (water, trip, entry) = try makeSample()
        let document = FangbuchBackup.document(waters: [water], trips: [trip],
                                               catches: [entry], now: .now)
        let waterID = water.id
        let tripID = trip.id
        let entryID = entry.id

        // Welt löschen und aus dem Backup wiederherstellen.
        try TestStore.wipe()
        let result = try FangbuchBackup.restore(document, into: TestStore.context)
        // 1 Gewässer + 1 Regel + 1 Trip + 1 Fang.
        #expect(result == FangbuchBackup.RestoreResult(imported: 4, skipped: 0))

        let waters = try TestStore.context.fetch(FetchDescriptor<Water>())
        #expect(waters.count == 1)
        #expect(waters[0].id == waterID)
        #expect(waters[0].speciesRules.count == 1)

        let catches = try TestStore.context.fetch(FetchDescriptor<Catch>())
        #expect(catches.count == 1)
        #expect(catches[0].id == entryID)
        #expect(catches[0].water?.id == waterID)
        #expect(catches[0].trip?.id == tripID)
        #expect(catches[0].photoData == Data([0xFF, 0xD8, 0x01, 0x02]))
        #expect(catches[0].weatherRaw == "rain")
    }

    @Test func restoreIsIdempotent() throws {
        try TestStore.wipe()
        let (water, trip, entry) = try makeSample()
        let document = FangbuchBackup.document(waters: [water], trips: [trip],
                                               catches: [entry], now: .now)

        // Direkt in den vollen Container einspielen: alles wird übersprungen.
        let result = try FangbuchBackup.restore(document, into: TestStore.context)
        #expect(result.imported == 0)
        #expect(result.skipped == 4)
        #expect(try TestStore.context.fetch(FetchDescriptor<Catch>()).count == 1)
        #expect(try TestStore.context.fetch(FetchDescriptor<Trip>()).count == 1)
    }

    @Test func unknownWaterIDImportsCatchWithoutWater() throws {
        try TestStore.wipe()
        let document = FangbuchBackup.Document(
            version: 1, exportedAt: .now, waters: [], trips: [],
            catches: [FangbuchBackup.CatchDTO(
                id: UUID(), speciesName: "Barsch", count: 2,
                date: date(2026, 6, 1), lengthCm: nil, weightGrams: nil,
                bait: nil, notes: nil, photoJpegBase64: nil, weatherRaw: nil,
                airTempCelsius: nil, createdAt: date(2026, 6, 1),
                waterID: UUID(), tripID: nil)])   // Gewässer-ID existiert nicht
        let result = try FangbuchBackup.restore(document, into: TestStore.context)
        #expect(result.imported == 1)
        let catches = try TestStore.context.fetch(FetchDescriptor<Catch>())
        #expect(catches.count == 1)
        #expect(catches[0].water == nil)   // Daten > Verknüpfung: nicht verloren
    }
}
