import Foundation
import AVFoundation

// Eigene Töne (Pro): Import, Zuschnitt auf höchstens 10 s, Zuordnung zu Fahrtbeginn/Fahrtende.
// Die Dateien liegen im App-Group-Container mit Dateischutz bis zum ersten Entsperren, weil die
// Automation meist bei gesperrtem iPhone läuft.

struct CustomSound: Codable, Equatable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var fileName: String
    var duration: TimeInterval
}

enum SoundEvent { case start, end }

/// Was einem Ereignis zugeordnet ist.
enum SoundChoice: Codable, Hashable {
    case set(SoundSet)
    case custom(UUID)
}

/// `nil` = das in den Einstellungen gewählte Set.
struct SoundAssignment: Codable, Equatable {
    var start: SoundChoice?
    var end: SoundChoice?

    subscript(event: SoundEvent) -> SoundChoice? {
        get { event == .start ? start : end }
        set { if event == .start { start = newValue } else { end = newValue } }
    }
}

/// Was tatsächlich abgespielt wird.
enum SoundSource: Equatable {
    case bundled(String)
    case file(String)
}

enum SoundResolver {
    /// Ohne Pro nur das Gratis-Set; eine gelöschte oder gesperrte eigene Datei fällt aufs Set zurück.
    static func source(for event: SoundEvent, settings: Settings, assignment: SoundAssignment,
                       library: [CustomSound], isPro: Bool) -> SoundSource {
        func bundled(_ set: SoundSet) -> SoundSource {
            let playable = (set.isFree || isPro) ? set : SoundSet.classic
            return .bundled(event == .start ? playable.greetingFile : playable.arrivalFile)
        }
        switch assignment[event] {
        case .custom(let id):
            if isPro, let sound = library.first(where: { $0.id == id }) { return .file(sound.fileName) }
            return bundled(settings.soundSet)
        case .set(let set):
            return bundled(set)
        case nil:
            return bundled(settings.soundSet)
        }
    }
}

/// Ausschnitt aus einer Audiodatei, höchstens `maxLength` Sekunden lang.
enum SoundTrim {
    static let maxLength: TimeInterval = 10

    struct Selection: Equatable {
        var start: TimeInterval
        var length: TimeInterval
    }

    /// Spätester sinnvoller Beginn, damit noch volle 10 s bleiben.
    static func latestStart(total: TimeInterval) -> TimeInterval {
        max(0, total - maxLength)
    }

    static func selection(start: TimeInterval, total: TimeInterval) -> Selection {
        let safeTotal = max(0, total.isFinite ? total : 0)
        let clamped = min(max(0, start.isFinite ? start : 0), latestStart(total: safeTotal))
        return Selection(start: clamped, length: min(maxLength, safeTotal - clamped))
    }

    /// „1:05" für die Anzeige des Ausschnitts.
    static func clock(_ seconds: TimeInterval) -> String {
        let whole = Int(max(0, seconds).rounded())
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }
}

enum CustomSoundError: Error {
    case unreadable, notAudio, protected, tooLarge, libraryFull, exportFailed

    var messageKey: String {
        switch self {
        case .unreadable: return "sounds.error.unreadable"
        case .notAudio: return "sounds.error.notAudio"
        case .protected: return "sounds.error.protected"
        case .tooLarge: return "sounds.error.tooLarge"
        case .libraryFull: return "sounds.error.full"
        case .exportFailed: return "sounds.error.export"
        }
    }
}

/// Dateioperationen. Bewusst nicht @MainActor: alles läuft abseits des Main-Threads.
enum CustomSoundFiles {
    static let maxCount = 12
    /// Größere Dateien sind für einen 10-Sekunden-Ton sinnlos und blockieren nur das Kopieren.
    static let maxSourceBytes: Int64 = 300_000_000

    static var directory: URL? {
        guard let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id) else {
            return nil
        }
        let dir = base.appendingPathComponent("CustomSounds", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(
                at: dir, withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        }
        return dir
    }

    static func url(for fileName: String) -> URL? {
        directory?.appendingPathComponent(fileName)
    }

    struct Prepared: Equatable, Identifiable {
        var url: URL
        var name: String
        var duration: TimeInterval
        var id: URL { url }
    }

    /// Kopiert die gewählte Datei in den Temp-Ordner (Security-Scope gilt nur kurz) und prüft sie.
    static func prepare(picked: URL) async throws -> Prepared {
        let scoped = picked.startAccessingSecurityScopedResource()
        defer { if scoped { picked.stopAccessingSecurityScopedResource() } }

        let values = try? picked.resourceValues(forKeys: [.fileSizeKey])
        if let size = values?.fileSize, Int64(size) > maxSourceBytes { throw CustomSoundError.tooLarge }

        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(picked.pathExtension)
        do {
            try FileManager.default.copyItem(at: picked, to: temp)
        } catch {
            throw CustomSoundError.unreadable
        }

        do {
            let asset = AVURLAsset(url: temp)
            if try await asset.load(.hasProtectedContent) { throw CustomSoundError.protected }
            let tracks = try await asset.loadTracks(withMediaType: .audio)
            guard !tracks.isEmpty else { throw CustomSoundError.notAudio }
            let seconds = try await asset.load(.duration).seconds
            guard seconds.isFinite, seconds > 0 else { throw CustomSoundError.notAudio }
            return Prepared(url: temp, name: picked.deletingPathExtension().lastPathComponent, duration: seconds)
        } catch let error as CustomSoundError {
            try? FileManager.default.removeItem(at: temp)
            throw error
        } catch {
            try? FileManager.default.removeItem(at: temp)
            throw CustomSoundError.notAudio
        }
    }

    /// Schneidet den Ausschnitt als M4A in den App-Group-Container und löscht die Temp-Kopie.
    static func commit(_ prepared: Prepared, selection: SoundTrim.Selection) async throws -> CustomSound {
        defer { try? FileManager.default.removeItem(at: prepared.url) }
        guard let dir = directory else { throw CustomSoundError.exportFailed }
        let id = UUID()
        let fileName = id.uuidString + ".m4a"
        let target = dir.appendingPathComponent(fileName)

        let asset = AVURLAsset(url: prepared.url)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw CustomSoundError.exportFailed
        }
        session.timeRange = CMTimeRange(
            start: CMTime(seconds: selection.start, preferredTimescale: 600),
            duration: CMTime(seconds: selection.length, preferredTimescale: 600))
        do {
            try await session.export(to: target, as: .m4a)
            try FileManager.default.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: target.path)
        } catch {
            try? FileManager.default.removeItem(at: target)
            throw CustomSoundError.exportFailed
        }
        return CustomSound(id: id, name: prepared.name, fileName: fileName, duration: selection.length)
    }

    static func discard(_ prepared: Prepared) {
        try? FileManager.default.removeItem(at: prepared.url)
    }

    static func delete(_ fileName: String) {
        guard let url = url(for: fileName) else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

extension SharedStore {
    private static let customSoundsKey = "customSounds"
    private static let soundAssignmentKey = "soundAssignment"

    var customSounds: [CustomSound] {
        get {
            guard let data = defaults.data(forKey: Self.customSoundsKey) else { return [] }
            return (try? JSONDecoder().decode([CustomSound].self, from: data)) ?? []
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.customSoundsKey) }
    }

    var soundAssignment: SoundAssignment {
        get {
            guard let data = defaults.data(forKey: Self.soundAssignmentKey) else { return SoundAssignment() }
            return (try? JSONDecoder().decode(SoundAssignment.self, from: data)) ?? SoundAssignment()
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.soundAssignmentKey) }
    }
}
