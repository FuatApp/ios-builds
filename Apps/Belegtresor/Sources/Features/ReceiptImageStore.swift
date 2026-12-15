import UIKit

/// FileManager-Speicherung der Beleg-Fotos. Beleg-Fotos sind groß — sie liegen als JPEG-Dateien
/// auf der Platte, SwiftData hält nur den Dateinamen.
///
/// Pfad-Konvention (verbindlich):
/// `<Application Support>/Receipts/<item.id.uuidString>/<photo.id.uuidString>.jpg`
///
/// Die Dateien werden bewusst NICHT vom iCloud-Backup ausgeschlossen (Belege sind wertvoll).
enum ReceiptImageStore {

    enum StoreError: Error {
        case encodingFailed
    }

    static let maxDimension: CGFloat = 2048
    static let jpegQuality: CGFloat = 0.8

    /// Skaliert die längste Kante auf max. 2048 px, kodiert JPEG (0.8), legt den Item-Ordner
    /// bei Bedarf an, schreibt atomar und gibt den Dateinamen zurück.
    static func save(_ image: UIImage, itemID: UUID, photoID: UUID) throws -> String {
        let directory = try itemDirectory(itemID: itemID)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        guard let data = processedJPEG(from: image) else {
            throw StoreError.encodingFailed
        }

        let fileName = photoID.uuidString + ".jpg"
        try data.write(to: directory.appendingPathComponent(fileName), options: .atomic)
        return fileName
    }

    /// Schreibt fertige JPEG-Daten unter vorgegebenem Dateinamen (Backup-Restore:
    /// die Daten sind schon durch `processedJPEG` gelaufen — nicht erneut kodieren).
    static func saveData(_ data: Data, itemID: UUID, fileName: String) throws {
        let directory = try itemDirectory(itemID: itemID)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: directory.appendingPathComponent(fileName), options: .atomic)
    }

    /// `nil` bei fehlender/kaputter Datei — nie crashen.
    static func load(itemID: UUID, fileName: String) -> UIImage? {
        guard let data = loadData(itemID: itemID, fileName: fileName) else { return nil }
        return UIImage(data: data)
    }

    /// Rohdaten fürs PDF-Rendering (Data ist Sendable — sicher über Task-Grenzen).
    static func loadData(itemID: UUID, fileName: String) -> Data? {
        guard let directory = try? itemDirectory(itemID: itemID) else { return nil }
        return try? Data(contentsOf: directory.appendingPathComponent(fileName))
    }

    /// Fehler still ignorieren (Datei evtl. schon weg).
    static func delete(itemID: UUID, fileName: String) {
        guard let directory = try? itemDirectory(itemID: itemID) else { return }
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(fileName))
    }

    /// Löscht den ganzen Item-Ordner. Muss beim Löschen eines `PurchaseItem` aufgerufen werden
    /// (SwiftData-Cascade löscht nur die Datensätze, nicht die Dateien).
    static func deleteAll(itemID: UUID) {
        guard let directory = try? itemDirectory(itemID: itemID) else { return }
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Intern

    private static func itemDirectory(itemID: UUID) throws -> URL {
        // Application Support existiert nicht automatisch → create: true.
        let support = try FileManager.default.url(for: .applicationSupportDirectory,
                                                  in: .userDomainMask,
                                                  appropriateFor: nil,
                                                  create: true)
        return support
            .appendingPathComponent("Receipts", isDirectory: true)
            .appendingPathComponent(itemID.uuidString, isDirectory: true)
    }

    /// Längste Kante auf `maxDimension` begrenzen, dann JPEG kodieren.
    private static func processedJPEG(from image: UIImage) -> Data? {
        let size = image.size
        let longest = max(size.width, size.height)
        let scaled: UIImage
        if longest > maxDimension, longest > 0 {
            let scale = maxDimension / longest
            let newSize = CGSize(width: size.width * scale, height: size.height * scale)
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = 1
            scaled = UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: newSize))
            }
        } else {
            scaled = image
        }
        return scaled.jpegData(compressionQuality: jpegQuality)
    }
}
