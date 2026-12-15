import PDFKit
import UIKit

/// Rendert die ersten Seiten einer PDF-Rechnung als Bilder für die bestehende Foto-Pipeline —
/// PDFs aus Online-Käufen sind der häufigste garantierelevante Beleg-Typ.
enum PDFReceiptImporter {

    /// Mehr Seiten braucht kein Beleg; schützt vor 200-Seiten-Fehlgriffen.
    static let maxPages = 4

    /// `nil`, wenn die Datei kein lesbares PDF ist (kaputt oder passwortgeschützt).
    static func renderPages(from url: URL) -> [UIImage]? {
        // fileImporter liefert security-scoped URLs — ohne Zugriffsklammer liest PDFKit nichts.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        guard let document = PDFDocument(url: url), !document.isLocked,
              document.pageCount > 0 else { return nil }

        var images: [UIImage] = []
        for index in 0..<min(document.pageCount, maxPages) {
            guard let page = document.page(at: index) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            guard bounds.width > 0, bounds.height > 0 else { continue }
            let scale = ReceiptImageStore.maxDimension / max(bounds.width, bounds.height)
            let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
            let thumbnail = page.thumbnail(of: size, for: .mediaBox)

            // Auf Weiß rendern: transparente PDF-Hintergründe würden als JPEG schwarz.
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                UIColor.white.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                thumbnail.draw(in: CGRect(origin: .zero, size: size))
            }
            images.append(image)
        }
        return images.isEmpty ? nil : images
    }
}
