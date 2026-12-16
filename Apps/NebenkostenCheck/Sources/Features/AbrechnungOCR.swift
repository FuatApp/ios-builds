import Foundation
import UIKit
import Vision

/// Liest Kostenzeilen (Bezeichnung + Betrag) aus einem Abrechnungs-Scan — komplett
/// on-device (Vision). Anders als der Kassenbon-OCR aus Belegtresor zielt die
/// Heuristik auf TABELLEN-Zeilen: „Bezeichnung … Betrag" mit Kategorie-Zuordnung
/// per Signalwort. Die Heuristik (`extract`) ist pure Funktion über den erkannten
/// Textzeilen und damit deterministisch testbar. Bewusst konservativ:
/// Ergebnisse sind nur ein VORSCHLAG zur Vorbefüllung — der Nutzer bestätigt jede
/// Zeile einzeln und kann Kategorie/Betrag korrigieren.
enum AbrechnungOCR {

    struct ErkanntePosition: Equatable, Sendable, Identifiable {
        let id: UUID
        let bezeichnung: String
        let betrag: Decimal
        /// Katalog-ID, wenn ein Signalwort eindeutig gepasst hat — sonst `nil`
        /// (Nutzer wählt im Editor).
        let kategorieID: String?

        init(bezeichnung: String, betrag: Decimal, kategorieID: String?) {
            self.id = UUID()
            self.bezeichnung = bezeichnung
            self.betrag = betrag
            self.kategorieID = kategorieID
        }

        static func == (lhs: ErkanntePosition, rhs: ErkanntePosition) -> Bool {
            lhs.bezeichnung == rhs.bezeichnung && lhs.betrag == rhs.betrag
                && lhs.kategorieID == rhs.kategorieID
        }
    }

    // MARK: - Vision

    /// Texterkennung + Heuristik. Gibt bei jedem Fehler eine leere Liste zurück — nie werfen.
    static func recognize(in image: UIImage) async -> [ErkanntePosition] {
        guard let cgImage = image.cgImage else { return [] }
        let lines: [String] = await withCheckedContinuation { continuation in
            // Alle Vision-Objekte leben komplett auf der Background-Queue —
            // über die Task-Grenze wandern nur Sendables (Muster Belegtresor).
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest { request, _ in
                    let lines = (request.results as? [VNRecognizedTextObservation])?
                        .compactMap { $0.topCandidates(1).first?.string } ?? []
                    continuation.resume(returning: lines)
                }
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["de-DE"]
                // Beträge sind keine Wörter — Sprachkorrektur würde Ziffern „verbessern".
                request.usesLanguageCorrection = false
                do {
                    try VNImageRequestHandler(cgImage: cgImage).perform([request])
                } catch {
                    continuation.resume(returning: [])
                }
            }
        }
        return extract(from: lines)
    }

    // MARK: - Heuristik (pur, testbar)

    /// Signalwörter → Katalog-ID. REIHENFOLGE ZÄHLT: spezifisch vor generisch
    /// („abwasser" vor „wasser", „warmwasser" vor „wasser", „heizungswartung"
    /// vor „heizung"). Alle Vergleiche auf der kleingeschriebenen Zeile.
    static let kategorieSignale: [(signal: String, kategorieID: String)] = [
        ("grundsteuer", "grundsteuer"),
        ("heizungswartung", "heizungswartung"),
        ("wartung heizung", "heizungswartung"),
        ("brennerwartung", "heizungswartung"),
        ("warmwasser", "warmwasser"),
        ("abwasser", "entwaesserung"),
        ("entwässerung", "entwaesserung"),
        ("entwasserung", "entwaesserung"),
        ("kanalgeb", "entwaesserung"),
        ("niederschlagswasser", "entwaesserung"),
        ("kaltwasser", "wasser"),
        ("wasserversorgung", "wasser"),
        ("wassergeld", "wasser"),
        ("wasser", "wasser"),
        ("heizung", "heizung"),
        ("heizkosten", "heizung"),
        ("brennstoff", "heizung"),
        ("fernwärme", "heizung"),
        ("fernwarme", "heizung"),
        ("aufzug", "aufzug"),
        ("fahrstuhl", "aufzug"),
        ("lift", "aufzug"),
        ("straßenreinigung", "strassenreinigung"),
        ("strassenreinigung", "strassenreinigung"),
        ("winterdienst", "winterdienst"),
        ("schneebeseitigung", "winterdienst"),
        ("schneeräum", "winterdienst"),
        ("müllabfuhr", "muellbeseitigung"),
        ("müllbeseitigung", "muellbeseitigung"),
        ("müllentsorgung", "muellbeseitigung"),
        ("mullabfuhr", "muellbeseitigung"),
        ("abfall", "muellbeseitigung"),
        ("müll", "muellbeseitigung"),
        ("treppenhausreinigung", "gebaeudereinigung"),
        ("hausreinigung", "gebaeudereinigung"),
        ("gebäudereinigung", "gebaeudereinigung"),
        ("gebaudereinigung", "gebaeudereinigung"),
        ("reinigung", "gebaeudereinigung"),
        ("ungeziefer", "ungeziefer"),
        ("schädlingsbekämpfung", "ungeziefer"),
        ("gartenpflege", "gartenpflege"),
        ("garten", "gartenpflege"),
        ("außenanlagen", "gartenpflege"),
        ("allgemeinstrom", "beleuchtung"),
        ("hausstrom", "beleuchtung"),
        ("beleuchtung", "beleuchtung"),
        ("hausbeleuchtung", "beleuchtung"),
        ("schornsteinfeger", "schornsteinfeger"),
        ("schornstein", "schornsteinfeger"),
        ("kaminkehrer", "schornsteinfeger"),
        ("kehrgebühr", "schornsteinfeger"),
        ("gebäudeversicherung", "versicherung"),
        ("sachversicherung", "versicherung"),
        ("haftpflicht", "versicherung"),
        ("versicherung", "versicherung"),
        ("hauswart", "hauswart"),
        ("hausmeister", "hauswart"),
        ("kabelfernsehen", "antenneKabel"),
        ("kabelgebühr", "antenneKabel"),
        ("kabel", "antenneKabel"),
        ("antenne", "antenneKabel"),
        ("breitband", "antenneKabel"),
        ("waschküche", "waeschepflege"),
        ("wäschepflege", "waeschepflege"),
        ("verwaltungskosten", "verwaltung"),
        ("verwaltung", "verwaltung"),
        ("hausverwaltung", "verwaltung"),
        ("instandhaltung", "instandhaltung"),
        ("instandsetzung", "instandhaltung"),
        ("reparatur", "instandhaltung"),
        ("kontoführung", "bankgebuehren"),
        ("bankgebühr", "bankgebuehren"),
        ("porto", "portoBuero"),
        ("dachrinnen", "sonstige"),
        ("rauchmelder", "sonstige"),
        ("rauchwarnmelder", "sonstige"),
        ("legionellen", "sonstige"),
        ("sonstige", "sonstige")
    ]

    /// Geldbetrag = Zahl mit exakt zwei Nachkommastellen (verhindert Mengen,
    /// Flächen, Prozentsätze; Muster Belegtresor). Datumsfragmente ausgeschlossen.
    private static let moneyPattern = try! NSRegularExpression(
        // NBSP als ICU-Escape \x{00A0}: im Raw-String kommt \u{00A0} woertlich bei
        // ICU an und ist dort UNGUELTIG -> try! crashte App und Test-Host (CI-Lauf 9).
        pattern: #"(?<![\d.,])\d{1,3}(?:[.,\x{00A0} ]\d{3})*[.,]\d{2}(?![\d%]|\.\d)"#
    )

    /// Zeilen, die trotz Betrag KEINE Kostenposition sind (Summen, Vorauszahlungen,
    /// Salden) — die würden die Vorbefüllung verfälschen.
    /// Bewusst KEIN blankes „miete" — das würde jede Zeile mit „Mieter(-anteil)"
    /// fälschlich ausschließen; nur die konkreten Miet-Zeilen.
    private static let ausschlussSignale = [
        "vorauszahlung", "guthaben", "nachzahlung", "gesamtsumme", "gesamtbetrag",
        "summe", "saldo", "zwischensumme", "ihre zahlung", "bereits gezahlt",
        "kaltmiete", "grundmiete", "nettomiete", "gesamtkosten des hauses",
        "iban", "datum", "seite"
    ]

    /// Kern-Heuristik: Zeile → (Bezeichnung, letzter Betrag der Zeile, Kategorie?).
    /// Nur Zeilen mit erkennbarem Text VOR dem Betrag werden übernommen.
    static func extract(from lines: [String]) -> [ErkanntePosition] {
        var ergebnis: [ErkanntePosition] = []

        for line in lines {
            let lowered = line.lowercased()
            if ausschlussSignale.contains(where: lowered.contains) { continue }

            // Letzter Geldbetrag der Zeile = Mieteranteil-Spalte (Tabellen enden
            // rechts mit dem Anteil des Mieters; davor stehen ggf. Gesamtkosten).
            // Prozentsätze („70,00 %") sind keine Beträge (Muster Belegtresor).
            let range = NSRange(line.startIndex..., in: line)
            let matches = moneyPattern.matches(in: line, range: range).filter { match in
                guard let r = Range(match.range, in: line) else { return false }
                let after = line[r.upperBound...].drop(while: { $0 == " " })
                return after.first != "%"
            }
            guard let last = matches.last,
                  let matchRange = Range(last.range, in: line),
                  let betrag = BetragParser.parse(String(line[matchRange])),
                  betrag > 0, betrag < 100_000 else { continue }

            // Bezeichnung = Text vor dem ERSTEN Betrag, bereinigt.
            var bezeichnung = line
            if let first = matches.first, let firstRange = Range(first.range, in: line) {
                bezeichnung = String(line[line.startIndex..<firstRange.lowerBound])
            }
            bezeichnung = bezeichnung
                .trimmingCharacters(in: CharacterSet(charactersIn: " .:·-–€\t"))
                .trimmingCharacters(in: .whitespaces)
            // Ohne Klartext-Bezeichnung keine sinnvolle Position (reine Zahlenzeile).
            guard bezeichnung.count >= 3,
                  bezeichnung.rangeOfCharacter(from: .letters) != nil else { continue }

            let kategorieID = kategorieSignale
                .first { lowered.contains($0.signal) }?
                .kategorieID

            ergebnis.append(ErkanntePosition(bezeichnung: bezeichnung,
                                             betrag: betrag,
                                             kategorieID: kategorieID))
        }
        return ergebnis
    }
}
