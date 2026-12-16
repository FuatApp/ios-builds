import UIKit

/// Sendable-Eingabemodell fürs Prüfbericht-PDF: alle Texte werden auf dem MainActor
/// vor-lokalisiert und formatiert übergeben — das Rendering läuft dann sicher auf
/// einem Hintergrund-Task (Swift 6; Muster: Belegtresor/ClaimPDFRenderer, statt
/// Kassenbon-Fotos hier Kostenzeilen-Tabellen mit Ampel-Spalte).
struct PruefberichtPDFInput: Sendable {

    struct Zeile: Sendable {
        let bezeichnung: String
        let betrag: String            // formatiert, z. B. "260,00 €"
        let proQm: String             // "0,31 €/m²·Monat" oder "—"
        let referenz: String          // "Ø 0,21" oder "—"
        /// nil = keine Ampel (kein Referenzwert); sonst gruen/gelb/rot.
        let stufe: AmpelCheck.Stufe?
        let stufeLabel: String        // Text-Label — Bericht funktioniert auch in s/w
    }

    struct Abschnitt: Sendable {
        let titel: String
        let zeilen: [String]          // fertige Textzeilen
    }

    struct RGB: Sendable {
        let red: CGFloat
        let green: CGFloat
        let blue: CGFloat
    }

    let titel: String                 // "Prüfprotokoll Nebenkostenabrechnung"
    let untertitel: String            // "Musterstraße 12 · 01.01.–31.12.2024"
    let erstelltText: String
    let stammdatenZeilen: [String]    // Zeitraum, Zugang, Fläche, Vorauszahlungen
    let formalAbschnitt: Abschnitt
    let umlageAbschnitt: Abschnitt
    let ampelTitel: String
    let ampelKopf: (bezeichnung: String, betrag: String, proQm: String,
                    referenz: String, stufe: String)
    let ampelZeilen: [Zeile]
    let ampelQuelle: String           // DMB-Quellenzeile (Referenzjahr!)
    let gesamtZeile: String
    let para35aAbschnitt: Abschnitt
    let pflichtHinweis: String        // Ampel-Pflichttext (BGH VIII ZR 340/10)
    let disclaimer: String            // RDG-Disclaimer, Fußzeile JEDER Seite
    let footerText: String            // "Erstellt mit Nebenkosten-Check"
    let accent: RGB
    let fileName: String
}

/// Prüfbericht als A4-PDF (Pro): Stammdaten, Formal-Check, Umlage-Befunde,
/// Ampel-Tabelle je Position, §35a-Auszug. RDG-Disclaimer auf JEDER Seite.
/// `render` ist bewusst nonisolated — `UIGraphicsPDFRenderer` ist off-main
/// dokumentiert sicher, `PruefberichtPDFInput` ist vollständig Sendable.
enum PruefberichtPDF {

    private enum Layout {
        static let pageSize = CGSize(width: 595.2, height: 841.8)   // A4 in pt
        static let margin: CGFloat = 48
        static var contentWidth: CGFloat { pageSize.width - margin * 2 }
        static let rowHeight: CGFloat = 18
        static let footerReserve: CGFloat = 46
        static var contentBottom: CGFloat { pageSize.height - margin - footerReserve }
    }

    /// Ampel-Farben; zusätzlich trägt jede Zeile das Text-Label (s/w-tauglich).
    private static func farbe(fuer stufe: AmpelCheck.Stufe) -> UIColor {
        switch stufe {
        case .gruen: return UIColor(red: 0.22, green: 0.60, blue: 0.36, alpha: 1)
        case .gelb: return UIColor(red: 0.86, green: 0.65, blue: 0.10, alpha: 1)
        case .rot: return UIColor(red: 0.78, green: 0.24, blue: 0.20, alpha: 1)
        }
    }

    static func render(_ input: PruefberichtPDFInput) -> Data {
        let bounds = CGRect(origin: .zero, size: Layout.pageSize)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)

        let titleFont = UIFont.boldSystemFont(ofSize: 22)
        let subtitleFont = UIFont.systemFont(ofSize: 12)
        let sectionFont = UIFont.boldSystemFont(ofSize: 13)
        let bodyFont = UIFont.systemFont(ofSize: 10.5)
        let smallFont = UIFont.systemFont(ofSize: 8.5)
        let gray = UIColor.darkGray

        return renderer.pdfData { context in
            var pageNumber = 0
            var y: CGFloat = 0

            func drawText(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat,
                          height: CGFloat? = nil, font: UIFont,
                          color: UIColor = .black, rightAligned: Bool = false) {
                let paragraph = NSMutableParagraphStyle()
                paragraph.lineBreakMode = .byTruncatingTail
                paragraph.alignment = rightAligned ? .right : .left
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: font, .foregroundColor: color, .paragraphStyle: paragraph
                ]
                (text as NSString).draw(
                    in: CGRect(x: x, y: y, width: width,
                               height: height ?? (font.lineHeight + 3)),
                    withAttributes: attributes
                )
            }

            /// Mehrzeiliger Textblock; gibt die verbrauchte Höhe zurück.
            func drawWrapped(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat,
                             font: UIFont, color: UIColor = .black) -> CGFloat {
                let paragraph = NSMutableParagraphStyle()
                paragraph.lineBreakMode = .byWordWrapping
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: font, .foregroundColor: color, .paragraphStyle: paragraph
                ]
                let bounding = (text as NSString).boundingRect(
                    with: CGSize(width: width, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin],
                    attributes: attributes, context: nil
                )
                (text as NSString).draw(
                    in: CGRect(x: x, y: y, width: width, height: ceil(bounding.height) + 2),
                    withAttributes: attributes
                )
                return ceil(bounding.height) + 2
            }

            // RDG-Disclaimer + Seitenzahl auf JEDER Seite.
            func beginPage() {
                context.beginPage()
                pageNumber += 1
                let footerY = Layout.pageSize.height - Layout.margin - 24
                _ = drawWrapped(input.disclaimer, x: Layout.margin, y: footerY,
                                width: Layout.contentWidth - 60, font: smallFont, color: gray)
                drawText(input.footerText, x: Layout.margin, y: footerY - 12,
                         width: Layout.contentWidth - 70, font: smallFont, color: gray)
                drawText("\(pageNumber)", x: Layout.pageSize.width - Layout.margin - 40,
                         y: footerY - 12, width: 40, font: smallFont, color: gray,
                         rightAligned: true)
                y = Layout.margin
            }

            func ensureSpace(_ needed: CGFloat) {
                if y + needed > Layout.contentBottom { beginPage() }
            }

            func drawAbschnitt(_ abschnitt: PruefberichtPDFInput.Abschnitt) {
                guard !abschnitt.zeilen.isEmpty else { return }
                ensureSpace(24 + Layout.rowHeight)
                drawText(abschnitt.titel, x: Layout.margin, y: y,
                         width: Layout.contentWidth, font: sectionFont)
                y += 20
                for zeile in abschnitt.zeilen {
                    ensureSpace(Layout.rowHeight * 2)
                    y += drawWrapped(zeile, x: Layout.margin, y: y,
                                     width: Layout.contentWidth, font: bodyFont)
                    y += 4
                }
                y += 10
            }

            // ---------------------------------------------------------------- Seite 1
            beginPage()

            // Kopf: Akzentlinie + Titel + Erstelldatum.
            let accent = UIColor(red: input.accent.red, green: input.accent.green,
                                 blue: input.accent.blue, alpha: 1)
            context.cgContext.setFillColor(accent.cgColor)
            context.cgContext.fill(CGRect(x: Layout.margin, y: y,
                                          width: Layout.contentWidth, height: 6))
            y += 18
            drawText(input.titel, x: Layout.margin, y: y,
                     width: Layout.contentWidth - 130, font: titleFont)
            drawText(input.erstelltText, x: Layout.pageSize.width - Layout.margin - 130,
                     y: y + 6, width: 130, font: subtitleFont, color: gray,
                     rightAligned: true)
            y += 32
            drawText(input.untertitel, x: Layout.margin, y: y,
                     width: Layout.contentWidth, font: subtitleFont, color: gray)
            y += 26

            // Stammdaten
            for zeile in input.stammdatenZeilen {
                drawText(zeile, x: Layout.margin, y: y, width: Layout.contentWidth,
                         font: bodyFont)
                y += Layout.rowHeight
            }
            y += 10

            // Formal-Check + Umlage-Befunde
            drawAbschnitt(input.formalAbschnitt)
            drawAbschnitt(input.umlageAbschnitt)

            // Ampel-Tabelle
            ensureSpace(70)
            drawText(input.ampelTitel, x: Layout.margin, y: y,
                     width: Layout.contentWidth, font: sectionFont)
            y += 20

            // Spalten: Punkt(14) | Bezeichnung | Betrag(70) | €/m²(80) | Ref(60) | Stufe(70)
            let colStufe: CGFloat = 70
            let colRef: CGFloat = 60
            let colQm: CGFloat = 80
            let colBetrag: CGFloat = 70
            let colDot: CGFloat = 14
            let colName = Layout.contentWidth - colStufe - colRef - colQm - colBetrag - colDot

            func drawAmpelRow(dot: AmpelCheck.Stufe?, name: String, betrag: String,
                              proQm: String, referenz: String, stufe: String,
                              font: UIFont, color: UIColor) {
                ensureSpace(Layout.rowHeight)
                var x = Layout.margin
                if let dot {
                    farbe(fuer: dot).setFill()
                    context.cgContext.fillEllipse(
                        in: CGRect(x: x + 2, y: y + 3, width: 8, height: 8))
                }
                x += colDot
                drawText(name, x: x, y: y, width: colName - 6, font: font, color: color)
                x += colName
                drawText(betrag, x: x, y: y, width: colBetrag - 6, font: font,
                         color: color, rightAligned: true)
                x += colBetrag
                drawText(proQm, x: x, y: y, width: colQm - 6, font: font,
                         color: color, rightAligned: true)
                x += colQm
                drawText(referenz, x: x, y: y, width: colRef - 6, font: font,
                         color: color, rightAligned: true)
                x += colRef
                drawText(stufe, x: x, y: y, width: colStufe, font: font,
                         color: color, rightAligned: true)
                y += Layout.rowHeight
            }

            drawAmpelRow(dot: nil,
                         name: input.ampelKopf.bezeichnung,
                         betrag: input.ampelKopf.betrag,
                         proQm: input.ampelKopf.proQm,
                         referenz: input.ampelKopf.referenz,
                         stufe: input.ampelKopf.stufe,
                         font: UIFont.boldSystemFont(ofSize: 9.5), color: gray)

            for zeile in input.ampelZeilen {
                drawAmpelRow(dot: zeile.stufe,
                             name: zeile.bezeichnung,
                             betrag: zeile.betrag,
                             proQm: zeile.proQm,
                             referenz: zeile.referenz,
                             stufe: zeile.stufeLabel,
                             font: bodyFont, color: .black)
            }
            y += 6
            ensureSpace(Layout.rowHeight * 2)
            drawText(input.gesamtZeile, x: Layout.margin, y: y,
                     width: Layout.contentWidth, font: UIFont.boldSystemFont(ofSize: 10.5))
            y += Layout.rowHeight
            y += drawWrapped(input.ampelQuelle, x: Layout.margin, y: y,
                             width: Layout.contentWidth, font: smallFont, color: gray)
            y += 12

            // §35a-Auszug
            drawAbschnitt(input.para35aAbschnitt)

            // Pflicht-Hinweis (Ampel = Anhaltspunkt, BGH VIII ZR 340/10)
            ensureSpace(60)
            y += drawWrapped(input.pflichtHinweis, x: Layout.margin, y: y,
                             width: Layout.contentWidth, font: smallFont, color: gray)
        }
    }

    /// Rendert und schreibt die Temp-Datei fürs System-ShareSheet. `nil` bei Schreibfehler.
    static func writeTemporaryPDF(_ input: PruefberichtPDFInput) -> URL? {
        let data = render(input)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(input.fileName)
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}
