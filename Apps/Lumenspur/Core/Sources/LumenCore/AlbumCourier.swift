import Foundation
import Photos

/// Was in „Fotos“ landet.
public enum DepositKind: Sendable { case still, movie }

/// Ob die App in „Fotos“ hinzufügen darf (nur Hinzufügen, nie Lesen).
public enum LibraryClearance: Sendable { case granted, denied }

/// Schnittstelle zur Mediathek; die Tests setzen eine Attrappe ein.
public protocol LibraryPort: AnyObject {
    func clearance() async -> LibraryClearance
    /// Legt die Datei in „Fotos“ ab; wirft bei Ablehnung mit dem Fehlercode der Mediathek.
    func deposit(_ file: URL, kind: DepositKind) async throws
}

/// Warum das Sichern nicht geklappt hat. Nichts wird still verworfen: die Datei bleibt erhalten.
public enum CourierSnag: Error, Equatable, Sendable {
    case noAccess
    case fileMissing
    case lowSpace(neededMB: Int, freeMB: Int)
    case refused(code: Int)
}

/// Bringt fertige Bilder und Videos nach „Fotos“. Prüft vorher Datei und freien Platz; lehnt die
/// Mediathek ein HEIF ab (Fehler 3302, ungültige Ressource), versucht es einmal als JPEG.
public final class AlbumCourier {
    /// Code der Mediathek für eine abgelehnte Ressource (PHPhotosError.invalidResource).
    public static let invalidResourceCode = 3302

    private let port: LibraryPort
    private let freeSpace: () -> Int64?
    private let jpegFallback: (URL) throws -> URL

    public init(port: LibraryPort, freeSpace: @escaping () -> Int64? = AlbumCourier.volumeFreeBytes,
                jpegFallback: @escaping (URL) throws -> URL) {
        self.port = port
        self.freeSpace = freeSpace
        self.jpegFallback = jpegFallback
    }

    public func deliver(_ file: URL, kind: DepositKind) async -> Result<Void, CourierSnag> {
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard FileManager.default.fileExists(atPath: file.path), size > 0 else { return .failure(.fileMissing) }
        // Die Mediathek braucht Platz für eine Kopie und Vorschaubilder; großzügig rechnen.
        let needed = Int64(size) * 3 + 30_000_000
        if let free = freeSpace(), free < needed {
            return .failure(.lowSpace(neededMB: Int(needed / 1_000_000), freeMB: Int(max(free, 0) / 1_000_000)))
        }
        guard await port.clearance() == .granted else { return .failure(.noAccess) }
        do {
            try await port.deposit(file, kind: kind)
            return .success(())
        } catch {
            let code = (error as NSError).code
            if code == Self.invalidResourceCode, kind == .still, file.pathExtension.lowercased() != "jpg",
               let plain = try? jpegFallback(file) {
                do {
                    try await port.deposit(plain, kind: .still)
                    return .success(())
                } catch {
                    return .failure(.refused(code: (error as NSError).code))
                }
            }
            return .failure(.refused(code: code))
        }
    }

    /// Freier Platz für wichtige Daten auf dem App-Volume.
    public static func volumeFreeBytes() -> Int64? {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }
}

/// Die echte Mediathek, nur mit Hinzufügen-Recht (`.addOnly`).
public final class PhotosAddPort: LibraryPort {
    public init() {}

    public func clearance() async -> LibraryClearance {
        var status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if status == .notDetermined {
            status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        }
        return (status == .authorized || status == .limited) ? .granted : .denied
    }

    public func deposit(_ file: URL, kind: DepositKind) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            let options = PHAssetResourceCreationOptions()
            options.shouldMoveFile = false
            options.originalFilename = file.lastPathComponent
            request.addResource(with: kind == .movie ? .video : .photo, fileURL: file, options: options)
        }
    }
}
