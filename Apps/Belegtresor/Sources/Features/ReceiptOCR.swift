import Foundation
import UIKit
import Vision

/// Liest Gesamtbetrag und Kaufdatum aus einem Beleg-Scan — komplett on-device (Vision).
/// Die Heuristik (`extract`) ist pure Funktion über den erkannten Textzeilen und damit
/// deterministisch testbar; bewusst konservativ: lieber nichts vorbefüllen als falsch.
enum ReceiptOCR {

    struct Extraction: Equatable {
        var price: Decimal?
        var purchaseDate: Date?
        var isEmpty: Bool { price == nil && purchaseDate == nil }
    }

    // MARK: - Vision

    /// Texterkennung + Heuristik. Gibt bei jedem Fehler eine leere Extraktion zurück — nie werfen.
    static func recognize(in image: UIImage, now: Date = .now) async -> Extraction {
        guard let cgImage = image.cgImage else { return Extraction() }
        let lines: [String] = await withCheckedContinuation { continuation in
            // Alle Vision-Objekte leben komplett auf der Background-Queue —
            // über die Task-Grenze wandern nur Sendables (CGImage, Continuation, [String]).
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest { request, _ in
                    let lines = (request.results as? [VNRecognizedTextObservation])?
                        .compactMap { $0.topCandidates(1).first?.string } ?? []
                    continuation.resume(returning: lines)
                }
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["de-DE", "en-US"]
                // Beträge/Daten sind keine Wörter — Sprachkorrektur würde Ziffern "verbessern".
                request.usesLanguageCorrection = false
                do {
                    try VNImageRequestHandler(cgImage: cgImage).perform([request])
                } catch {
                    continuation.resume(returning: [])
                }
            }
        }
        return extract(from: lines, now: now)
    }

    // MARK: - Heuristik (pur, testbar)

    static func extract(from lines: [String], now: Date,
                        calendar: Calendar = .current) -> Extraction {
        Extraction(price: bestPrice(in: lines),
                   purchaseDate: bestDate(in: lines, now: now, calendar: calendar))
    }

    // MARK: Betrag

    /// Zeilen, die typischerweise den ZU ZAHLENDEN Betrag tragen.
    private static let totalKeywords = [
        "zu zahlen", "gesamtbetrag", "gesamtsumme", "gesamt", "summe", "endbetrag",
        "rechnungsbetrag", "brutto", "total", "amount due", "grand total", "balance due",
    ]

    /// Geldbetrag = Zahl mit exakt zwei Nachkommastellen (verhindert Mengen, PLZ, Bon-Nummern).
    /// Lookbehind/-ahead schließen Datumsfragmente aus ("14.07" bzw. "06.26" in "12.06.26"
    /// sind keine Preise).
    private static let moneyPattern = try! NSRegularExpression(
        pattern: #"(?<![\d.,])\d{1,3}(?:[.,\x{00A0} ]\d{3})*[.,]\d{2}(?![\d%]|\.\d)"#
    )

    private static func bestPrice(in lines: [String]) -> Decimal? {
        var keywordAmounts: [Decimal] = []
        var allAmounts: [Decimal] = []

        for line in lines {
            let amounts = moneyAmounts(in: line)
            guard !amounts.isEmpty else { continue }
            allAmounts.append(contentsOf: amounts)
            let lowered = line.lowercased()
            // Steuerzeilen tragen nie den Endbetrag — nicht bevorzugen.
            let isTaxLine = lowered.contains("%") || lowered.contains("mwst")
                || lowered.contains("ust") || lowered.contains("vat") || lowered.contains("tax")
            if !isTaxLine, totalKeywords.contains(where: lowered.contains) {
                keywordAmounts.append(contentsOf: amounts)
            }
        }

        let candidates = keywordAmounts.isEmpty ? allAmounts : keywordAmounts
        // Größter Betrag: auf Bons steht Brutto/Gesamt immer über den Einzelposten.
        return candidates.filter { $0 > 0 && $0 < 1_000_000 }.max()
    }

    private static func moneyAmounts(in line: String) -> [Decimal] {
        let range = NSRange(line.startIndex..., in: line)
        return moneyPattern.matches(in: line, range: range).compactMap { match in
            guard let r = Range(match.range, in: line) else { return nil }
            // Prozentsätze ("19,00 %") sind keine Preise.
            let after = line[r.upperBound...].drop(while: { $0 == " " })
            if after.first == "%" { return nil }
            return PriceParser.parse(String(line[r]))
        }
    }

    // MARK: Datum

    /// Numerische Datumsformate; NSDataDetector wäre locale-abhängig und damit nicht deterministisch.
    private static let datePatterns: [(regex: NSRegularExpression, order: DateOrder)] = [
        (try! NSRegularExpression(pattern: #"(?<!\d)(\d{4})-(\d{1,2})-(\d{1,2})(?!\d)"#), .yearMonthDay),
        (try! NSRegularExpression(pattern: #"(?<!\d)(\d{1,2})\.(\d{1,2})\.(\d{2,4})(?!\d)"#), .dayMonthYear),
        (try! NSRegularExpression(pattern: #"(?<!\d)(\d{1,2})/(\d{1,2})/(\d{2,4})(?!\d)"#), .slashAmbiguous),
    ]

    private enum DateOrder { case yearMonthDay, dayMonthYear, slashAmbiguous }

    private static func bestDate(in lines: [String], now: Date, calendar: Calendar) -> Date? {
        var found: [Date] = []
        for line in lines {
            let range = NSRange(line.startIndex..., in: line)
            for (regex, order) in datePatterns {
                for match in regex.matches(in: line, range: range) {
                    guard let date = date(from: match, in: line, order: order,
                                          calendar: calendar) else { continue }
                    // Plausibel: nicht in der Zukunft, nicht älter als 15 Jahre.
                    if date <= now,
                       let floor = calendar.date(byAdding: .year, value: -15, to: now),
                       date >= floor {
                        found.append(date)
                    }
                }
            }
        }
        guard !found.isEmpty else { return nil }
        // Häufigstes Datum gewinnt (Kaufdatum steht oft mehrfach auf dem Beleg);
        // bei Gleichstand das zuerst gefundene.
        var counts: [Date: Int] = [:]
        for date in found { counts[date, default: 0] += 1 }
        let maxCount = counts.values.max()!
        return found.first { counts[$0] == maxCount }
    }

    private static func date(from match: NSTextCheckingResult, in line: String,
                             order: DateOrder, calendar: Calendar) -> Date? {
        func int(_ index: Int) -> Int? {
            guard let r = Range(match.range(at: index), in: line) else { return nil }
            return Int(line[r])
        }
        guard let a = int(1), let b = int(2), let c = int(3) else { return nil }

        let day: Int, month: Int, year: Int
        switch order {
        case .yearMonthDay:
            (year, month, day) = (a, b, c)
        case .dayMonthYear:
            (day, month, year) = (a, b, normalizeYear(c))
        case .slashAmbiguous:
            // US-üblich Monat/Tag — außer die erste Zahl kann nur ein Tag sein.
            if a > 12 {
                (day, month, year) = (a, b, normalizeYear(c))
            } else {
                (month, day, year) = (a, b, normalizeYear(c))
            }
        }

        var components = DateComponents(year: year, month: month, day: day, hour: 12)
        components.calendar = calendar
        guard components.isValidDate else { return nil }
        return calendar.date(from: components)
    }

    private static func normalizeYear(_ year: Int) -> Int {
        year < 100 ? 2000 + year : year
    }
}
