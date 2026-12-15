import UIKit

/// Sendable-Eingabemodell fürs Reklamations-PDF: alle Texte werden auf dem MainActor
/// vor-lokalisiert, Fotos als JPEG-`Data` übergeben — das Rendering läuft dann sicher
/// auf einem Hintergrund-Task (Swift 6).
struct ClaimPDFInput: Sendable {
    struct Row: Sendable {
        let label: String
        let value: String
        var emphasized: Bool = false
    }

    struct RGB: Sendable {
        let red: CGFloat
        let green: CGFloat
        let blue: CGFloat
    }

    let title: String                // "Reklamation / Garantiefall"
    let subtitle: String             // "Kaufnachweis & Garantiestatus"
    let createdText: String          // formatiertes Erstelldatum
    let rows: [Row]                  // Kaufdaten-Tabelle
    let noteLabel: String?           // nil, wenn keine Notiz
    let noteText: String?
    let receiptsHeading: String      // "Beleg-Fotos"
    let photoMissingText: String     // Zeile für fehlende Bilddateien
    let missingPhotoCount: Int
    let photoJPEGs: [Data]           // nur tatsächlich vorhandene Dateien
    let footerText: String           // "Erstellt mit Belegtresor"
    let disclaimerText: String       // Disclaimer auf der letzten Seite
    let accent: RGB                  // Akzentfarben-Linie im Kopf
    let fileName: String             // "Reklamation-<slug>-<yyyyMMdd>.pdf"
}

/// Reklamations-PDF (Pro): A4 hochkant, Beleg-Foto(s) + Kaufdaten + Garantiestatus.
/// `render` ist bewusst nonisolated — `UIGraphicsPDFRenderer` ist off-main dokumentiert sicher,
/// und `ClaimPDFInput` ist vollständig Sendable.
enum ClaimPDFRenderer {

    private enum Layout {
        static let pageSize = CGSize(width: 595.2, height: 841.8)   // A4 in pt
        static let margin: CGFloat = 48
        static var contentWidth: CGFloat { pageSize.width - margin * 2 }
        static let tableRowHeight: CGFloat = 22
        static let footerReserve: CGFloat = 40
        static var contentBottom: CGFloat { pageSize.height - margin - footerReserve }
    }

    // MARK: - Dateiname

    /// Slug aus dem Produktnamen: nur ASCII-Alphanumerik + Bindestriche.
    static func slugified(_ name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive],
                                  locale: Locale(identifier: "en_US"))
        var result = ""
        var lastWasDash = true
        for scalar in folded.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar), scalar.isASCII {
                result.unicodeScalars.append(scalar)
                lastWasDash = false
            } else if !lastWasDash {
                result.append("-")
                lastWasDash = true
            }
        }
        while result.hasSuffix("-") { result.removeLast() }
        return result.isEmpty ? "Beleg" : result
    }

    // MARK: - Rendern

    static func render(_ input: ClaimPDFInput) -> Data {
        let bounds = CGRect(origin: .zero, size: Layout.pageSize)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)

        let titleFont = UIFont.boldSystemFont(ofSize: 24)
        let subtitleFont = UIFont.systemFont(ofSize: 12)
        let labelFont = UIFont.systemFont(ofSize: 10)
        let valueFont = UIFont.systemFont(ofSize: 12)
        let valueBoldFont = UIFont.boldSystemFont(ofSize: 12)
        let headingFont = UIFont.boldSystemFont(ofSize: 13)
        let noteFont = UIFont.systemFont(ofSize: 11)
        let footFont = UIFont.systemFont(ofSize: 8.5)
        let gray = UIColor.darkGray

        // Fotos vorab dekodieren; kaputte Daten zählen als fehlend.
        let images: [UIImage] = input.photoJPEGs.compactMap { UIImage(data: $0) }
        let decodeFailures = input.photoJPEGs.count - images.count
        let missingCount = input.missingPhotoCount + decodeFailures
        // Seite 1 + je eine Folgeseite pro weiterem Foto.
        let totalPages = 1 + max(0, images.count - 1)

        return renderer.pdfData { context in
            var pageNumber = 0
            var y: CGFloat = 0

            func drawText(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat? = nil,
                          font: UIFont, color: UIColor = .black, rightAligned: Bool = false) {
                let paragraph = NSMutableParagraphStyle()
                paragraph.lineBreakMode = .byTruncatingTail
                paragraph.alignment = rightAligned ? .right : .left
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: font, .foregroundColor: color, .paragraphStyle: paragraph
                ]
                (text as NSString).draw(
                    in: CGRect(x: x, y: y, width: width, height: height ?? (font.lineHeight + 3)),
                    withAttributes: attributes
                )
            }

            func drawFooter() {
                let footerY = Layout.pageSize.height - Layout.margin - 12
                if pageNumber == totalPages {
                    // Disclaimer nur auf der letzten Seite, direkt über der Fußzeile.
                    drawText(input.disclaimerText, x: Layout.margin, y: footerY - 14,
                             width: Layout.contentWidth, font: footFont, color: gray)
                }
                drawText(input.footerText, x: Layout.margin, y: footerY,
                         width: Layout.contentWidth - 70, font: footFont, color: gray)
                drawText("\(pageNumber)/\(totalPages)",
                         x: Layout.pageSize.width - Layout.margin - 60, y: footerY,
                         width: 60, font: footFont, color: gray, rightAligned: true)
            }

            func beginPage() {
                context.beginPage()
                pageNumber += 1
                drawFooter()
                y = Layout.margin
            }

            /// Foto proportional in ein Rechteck einpassen, zentriert, 1 pt grauer Rahmen.
            func drawImageFitted(_ image: UIImage, in area: CGRect) {
                let size = image.size
                guard size.width > 0, size.height > 0, area.width > 0, area.height > 0 else { return }
                let scale = min(area.width / size.width, area.height / size.height, 1)
                let drawSize = CGSize(width: size.width * scale, height: size.height * scale)
                let origin = CGPoint(x: area.midX - drawSize.width / 2, y: area.minY)
                let rect = CGRect(origin: origin, size: drawSize)
                image.draw(in: rect)
                context.cgContext.setStrokeColor(UIColor.lightGray.cgColor)
                context.cgContext.setLineWidth(1)
                context.cgContext.stroke(rect)
            }

            // ---------------------------------------------------------------- Seite 1
            beginPage()

            // Kopf: Akzentfarben-Linie über die volle Satzbreite.
            let accentColor = UIColor(red: input.accent.red, green: input.accent.green,
                                      blue: input.accent.blue, alpha: 1)
            context.cgContext.setFillColor(accentColor.cgColor)
            context.cgContext.fill(CGRect(x: Layout.margin, y: y, width: Layout.contentWidth, height: 6))
            y += 18

            // Titel links, Erstelldatum rechts oben.
            drawText(input.title, x: Layout.margin, y: y, width: Layout.contentWidth - 130, font: titleFont)
            drawText(input.createdText, x: Layout.pageSize.width - Layout.margin - 130, y: y + 8,
                     width: 130, font: subtitleFont, color: gray, rightAligned: true)
            y += 34
            drawText(input.subtitle, x: Layout.margin, y: y, width: Layout.contentWidth,
                     font: subtitleFont, color: gray)
            y += 28

            // Kaufdaten-Tabelle (zweispaltig: Label grau, Wert daneben).
            let labelWidth: CGFloat = 150
            for row in input.rows {
                drawText(row.label, x: Layout.margin, y: y + 2, width: labelWidth,
                         font: labelFont, color: gray)
                drawText(row.value, x: Layout.margin + labelWidth, y: y,
                         width: Layout.contentWidth - labelWidth,
                         font: row.emphasized ? valueBoldFont : valueFont)
                y += Layout.tableRowHeight
            }
            y += 10

            // Notiz (max. 6 Zeilen, sonst gekürzt).
            if let noteLabel = input.noteLabel, let noteText = input.noteText, !noteText.isEmpty {
                drawText(noteLabel, x: Layout.margin, y: y, width: Layout.contentWidth,
                         font: labelFont, color: gray)
                y += 14
                let noteHeight = noteFont.lineHeight * 6
                drawText(noteText, x: Layout.margin, y: y, width: Layout.contentWidth,
                         height: noteHeight, font: noteFont)
                let used = min(
                    (noteText as NSString).boundingRect(
                        with: CGSize(width: Layout.contentWidth, height: .greatestFiniteMagnitude),
                        options: [.usesLineFragmentOrigin],
                        attributes: [.font: noteFont], context: nil
                    ).height,
                    noteHeight
                )
                y += used + 12
            }

            // Beleg-Fotos: Überschrift + evtl. Hinweis auf fehlende Dateien.
            if !images.isEmpty || missingCount > 0 {
                drawText(input.receiptsHeading, x: Layout.margin, y: y,
                         width: Layout.contentWidth, font: headingFont)
                y += 20
                if missingCount > 0 {
                    for _ in 0..<missingCount {
                        drawText(input.photoMissingText, x: Layout.margin, y: y,
                                 width: Layout.contentWidth, font: noteFont, color: gray)
                        y += 16
                    }
                    y += 4
                }
                // Erstes Foto in die Restfläche der Seite einpassen.
                if let first = images.first, y < Layout.contentBottom - 40 {
                    let area = CGRect(x: Layout.margin, y: y,
                                      width: Layout.contentWidth,
                                      height: Layout.contentBottom - y)
                    drawImageFitted(first, in: area)
                }
            }

            // ---------------------------------------------- Folgeseiten: je 1 weiteres Foto
            for image in images.dropFirst() {
                beginPage()
                let area = CGRect(x: Layout.margin, y: y,
                                  width: Layout.contentWidth,
                                  height: Layout.contentBottom - y)
                drawImageFitted(image, in: area)
            }
        }
    }
}
