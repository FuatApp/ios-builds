import Foundation
import UIKit

/// KERN-Artefakt (§10): Vereins-Fangliste als PDF (Pro). A4 hoch (595×842 pt), mehrseitig,
/// deterministisch paginiert (**32 Zeilen pro Seite**, `pageCount` als pure function).
/// Pflichtspalten der üblichen Vereins-Jahresmeldung:
/// Datum · Gewässer · Fischart · Anzahl · Länge (cm) · Gewicht.
enum ClubReportPDF {

    /// Fix, damit testbar (§10.2).
    static let rowsPerPage = 32

    /// `pageCount(rows: 0) == 1`, `(32) == 1`, `(33) == 2`, `(96) == 3`.
    static func pageCount(rows: Int) -> Int {
        max(1, Int((Double(rows) / Double(rowsPerPage)).rounded(.up)))
    }

    /// Eine fertig formatierte Tabellenzeile. Fehlende Maße als „–".
    struct ReportRow: Equatable {
        let date: Date
        let count: Int
        let dateText: String
        let waterText: String
        let speciesText: String
        let countText: String
        let lengthText: String
        let weightText: String
    }

    // MARK: - Zeilen bauen (pure, Test §13.1.10)

    /// Filtert auf Kalenderjahr (Fangdatum) + optional EIN Gewässer, sortiert chronologisch
    /// AUFSTEIGEND (Tie-Break `createdAt`) und formatiert alle Zellen.
    static func buildRows(catches: [CatchInput], year: Int, waterName: String?,
                          calendar: Calendar = .current,
                          locale: Locale = .current) -> [ReportRow] {
        let filtered = catches
            .filter { calendar.component(.year, from: $0.date) == year }
            .filter { entry in
                guard let waterName else { return true }
                return entry.waterName == waterName
            }
            .sorted {
                if $0.date != $1.date { return $0.date < $1.date }
                return $0.createdAt < $1.createdAt
            }

        let missing = "–"
        var dateStyle = Date.FormatStyle.dateTime.day(.twoDigits).month(.twoDigits).year()
        dateStyle.locale = locale
        dateStyle.calendar = calendar
        dateStyle.timeZone = calendar.timeZone

        return filtered.map { entry in
            ReportRow(
                date: entry.date,
                count: entry.count,
                dateText: entry.date.formatted(dateStyle),
                waterText: entry.waterName ?? missing,
                speciesText: entry.speciesName,
                countText: "\(entry.count)",
                lengthText: entry.lengthCm.map {
                    CatchFormatters.lengthText(cm: $0, locale: locale)
                } ?? missing,
                weightText: entry.weightGrams.map {
                    CatchFormatters.weightText(grams: $0, locale: locale)
                } ?? missing
            )
        }
    }

    // MARK: - Layout-Konstanten

    private enum Layout {
        static let pageSize = CGSize(width: 595, height: 842)   // A4 hoch in pt
        static let margin: CGFloat = 40
        static var contentWidth: CGFloat { pageSize.width - margin * 2 }   // 515
        static let rowHeight: CGFloat = 17
        static let tableHeaderHeight: CGFloat = 20
        static let firstPageHeaderHeight: CGFloat = 118
        static let followPageHeaderHeight: CGFloat = 28
        static let footerY: CGFloat = 806

        // Spaltenbreiten (Summe = 515): Datum | Gewässer | Fischart | Anzahl | Länge | Gewicht.
        static let widths: [CGFloat] = [72, 148, 140, 45, 50, 60]
        static var xPositions: [CGFloat] {
            var x = margin
            var result: [CGFloat] = []
            for width in widths {
                result.append(x)
                x += width
            }
            return result
        }
        /// Rechtsbündige Spalten: Anzahl, Länge, Gewicht.
        static let rightAligned: Set<Int> = [3, 4, 5]
        static let cellPadding: CGFloat = 4
    }

    // MARK: - Rendern + Temp-Datei

    /// Rendert und schreibt `Fangliste-{Jahr}.pdf` ins Temp-Verzeichnis; nil bei Fehler.
    @MainActor
    static func writeTemporaryPDF(year: Int, rows: [ReportRow],
                                  anglerName: String?, clubName: String?,
                                  memberNumber: String?, waterFilterLabel: String,
                                  anglingDays: Int? = nil, blankTrips: Int = 0,
                                  now: Date = .now) -> URL? {
        let data = render(year: year, rows: rows, anglerName: anglerName,
                          clubName: clubName, memberNumber: memberNumber,
                          waterFilterLabel: waterFilterLabel,
                          anglingDays: anglingDays, blankTrips: blankTrips, now: now)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Fangliste-\(year).pdf")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    /// Zeichnet das komplette PDF. Sprache = aktuelle App-Sprache (DE/EN).
    /// `anglingDays` (B1, aus den Trips): zusätzliche Summenzeile „Angeltage: N · davon
    /// ohne Fang: M" — genau die Zahl, die Gewässerwarte abfragen (inkl. Leermeldung).
    @MainActor
    static func render(year: Int, rows: [ReportRow],
                       anglerName: String?, clubName: String?, memberNumber: String?,
                       waterFilterLabel: String,
                       anglingDays: Int? = nil, blankTrips: Int = 0,
                       now: Date = .now) -> Data {
        let bounds = CGRect(origin: .zero, size: Layout.pageSize)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)

        let accent = UIColor(red: 0.10, green: 0.36, blue: 0.55, alpha: 1)
        let titleFont = UIFont.boldSystemFont(ofSize: 20)
        let infoFont = UIFont.systemFont(ofSize: 9)
        let headerFont = UIFont.boldSystemFont(ofSize: 9)
        let rowFont = UIFont.systemFont(ofSize: 9)
        let sumFont = UIFont.boldSystemFont(ofSize: 10)
        let footFont = UIFont.systemFont(ofSize: 7)
        let gray = UIColor.darkGray

        let title = String(localized: "report.title \(year)")
        let headers: [String] = [
            String(localized: "report.col.date"),
            String(localized: "report.col.water"),
            String(localized: "report.col.species"),
            String(localized: "report.col.count"),
            String(localized: "report.col.length"),
            String(localized: "report.col.weight")
        ]
        let createdText = String(localized: "report.created \(now.formatted(date: .abbreviated, time: .omitted))")
        let totalEntries = rows.count
        let totalFish = rows.reduce(0) { $0 + $1.count }
        let totalText = String(localized: "report.total \(totalEntries) \(totalFish)")
        let anglingDaysText: String? = anglingDays.map { days in
            String(localized: "report.anglingDays \(days) \(blankTrips)")
        }

        // Kopfzeilen aus den Settings — nur gefüllte (§10.1).
        var infoLines: [String] = []
        if let anglerName, !anglerName.isEmpty {
            infoLines.append(String(localized: "settings.angler.name") + ": " + anglerName)
        }
        if let clubName, !clubName.isEmpty {
            infoLines.append(String(localized: "settings.angler.club") + ": " + clubName)
        }
        if let memberNumber, !memberNumber.isEmpty {
            infoLines.append(String(localized: "settings.angler.member") + ": " + memberNumber)
        }
        infoLines.append(waterFilterLabel)
        infoLines.append(createdText)

        // ----- Paginierung vorab (deterministisch, für „Seite i/n") -----
        let pages = pageCount(rows: rows.count)
        let pageChunks: [[ReportRow]] = (0..<pages).map { page in
            let start = page * rowsPerPage
            guard start < rows.count else { return [] }
            let end = min(start + rowsPerPage, rows.count)
            return Array(rows[start..<end])
        }

        return renderer.pdfData { context in
            var y: CGFloat = 0
            var pageNumber = 0

            func draw(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat, font: UIFont,
                      color: UIColor = .black, rightAligned: Bool = false) {
                guard !text.isEmpty else { return }
                let paragraph = NSMutableParagraphStyle()
                // Sehr lange Artnamen/Köder: Zellen truncaten mit „…" (§14).
                paragraph.lineBreakMode = .byTruncatingTail
                paragraph.alignment = rightAligned ? .right : .left
                (text as NSString).draw(
                    in: CGRect(x: x, y: y, width: width - Layout.cellPadding, height: 30),
                    withAttributes: [.font: font, .foregroundColor: color,
                                     .paragraphStyle: paragraph])
            }

            func line(at y: CGFloat, color: UIColor = .lightGray, width: CGFloat = 0.5) {
                context.cgContext.setStrokeColor(color.cgColor)
                context.cgContext.setLineWidth(width)
                context.cgContext.move(to: CGPoint(x: Layout.margin, y: y))
                context.cgContext.addLine(to: CGPoint(x: Layout.pageSize.width - Layout.margin, y: y))
                context.cgContext.strokePath()
            }

            /// Fußzeile jeder Seite (§10.4): Attribution + Seitenzahl.
            func drawFooter() {
                draw(String(localized: "report.footer"), x: Layout.margin, y: Layout.footerY,
                     width: Layout.contentWidth - 80, font: footFont, color: gray)
                draw(String(localized: "report.page \(pageNumber) \(pages)"),
                     x: Layout.pageSize.width - Layout.margin - 80, y: Layout.footerY,
                     width: 80, font: footFont, color: gray, rightAligned: true)
            }

            /// Kopfzeile der Tabelle — auf JEDER Seite wiederholt (§10.2).
            func drawTableHeader() {
                for (index, header) in headers.enumerated() {
                    draw(header, x: Layout.xPositions[index], y: y, width: Layout.widths[index],
                         font: headerFont, rightAligned: Layout.rightAligned.contains(index))
                }
                y += Layout.tableHeaderHeight
                line(at: y - 5, color: .darkGray, width: 0.8)
            }

            func beginPage(first: Bool) {
                context.beginPage()
                pageNumber += 1
                drawFooter()
                y = Layout.margin
                if first {
                    draw(title, x: Layout.margin, y: y, width: Layout.contentWidth,
                         font: titleFont)
                    y += 28
                    line(at: y, color: accent, width: 2)   // Akzentlinie unter dem Titel
                    y += 8
                    for info in infoLines {
                        draw(info, x: Layout.margin, y: y, width: Layout.contentWidth,
                             font: infoFont, color: gray)
                        y += 12
                    }
                    y = Layout.margin + Layout.firstPageHeaderHeight
                } else {
                    draw(title, x: Layout.margin, y: y, width: Layout.contentWidth,
                         font: infoFont, color: gray)
                    y = Layout.margin + Layout.followPageHeaderHeight
                }
                drawTableHeader()
            }

            func drawRow(_ row: ReportRow, zebra: Bool) {
                if zebra {
                    context.cgContext.setFillColor(UIColor(white: 0.94, alpha: 1).cgColor)
                    context.cgContext.fill(CGRect(x: Layout.margin, y: y - 3,
                                                  width: Layout.contentWidth,
                                                  height: Layout.rowHeight))
                }
                let cells = [row.dateText, row.waterText, row.speciesText,
                             row.countText, row.lengthText, row.weightText]
                for (index, text) in cells.enumerated() {
                    draw(text, x: Layout.xPositions[index], y: y, width: Layout.widths[index],
                         font: rowFont, rightAligned: Layout.rightAligned.contains(index))
                }
                y += Layout.rowHeight
            }

            for (pageIndex, pageRows) in pageChunks.enumerated() {
                beginPage(first: pageIndex == 0)
                for (rowIndex, row) in pageRows.enumerated() {
                    drawRow(row, zebra: rowIndex.isMultiple(of: 2))
                }
            }

            // Summenzeile — nur auf der letzten Seite (§10.3). Platz ist durch
            // rowsPerPage = 32 immer garantiert (32 × 17 + Kopf + 2 Summenzeilen
            // < Fußzeilen-Grenze).
            y += 6
            line(at: y, color: .darkGray, width: 0.8)
            y += 6
            draw(totalText, x: Layout.margin, y: y, width: Layout.contentWidth, font: sumFont)
            if let anglingDaysText {
                y += 15
                draw(anglingDaysText, x: Layout.margin, y: y, width: Layout.contentWidth,
                     font: sumFont)
            }
        }
    }
}
