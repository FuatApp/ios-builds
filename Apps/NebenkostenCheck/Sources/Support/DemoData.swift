import Foundation
import SwiftData

/// Demo-Inhalte für Store-Screenshots. Wird NUR mit dem Launch-Argument
/// `-uiScreenshots` befüllt (Screenshot-CI) — nie im normalen Betrieb.
/// Der Container läuft dann ohnehin in-memory (NebenkostenCheckApp).
///
/// Die Beispiel-Abrechnung ist bewusst realistisch UND zeigt die Stärken der App:
/// überwiegend grüne Positionen, eine gelbe (Gebäudereinigung), der Hauswart-
/// Doppel-Check, die Kabel-TV-Rot-Regel und eine nicht umlagefähige Verwaltungs-
/// Position — plus §35a-Posten mit ausgewiesenem Lohnanteil.
@MainActor
enum DemoData {

    static func seedIfRequested(into container: ModelContainer) {
        guard CommandLine.arguments.contains("-uiScreenshots") else { return }
        let context = container.mainContext

        // Screenshot-Test startet EN und DE nacheinander im selben Container-Ordner;
        // in-memory ist das egal, aber defensiv trotzdem alles leeren.
        try? context.delete(model: Kostenposition.self)
        try? context.delete(model: Abrechnung.self)

        let calendar = Calendar.current
        func datum(_ jahr: Int, _ monat: Int, _ tag: Int) -> Date {
            calendar.date(from: DateComponents(year: jahr, month: monat, day: tag)) ?? .now
        }

        // Abrechnungsjahr 2024, zugegangen Mitte 2025 → Einwendungsfrist läuft noch
        // (lebendiger Countdown im Fristen-Screenshot).
        let abrechnung = Abrechnung(
            titel: NSLocalizedString("demo.titel", comment: ""),
            zeitraumBeginn: datum(2024, 1, 1),
            zeitraumEnde: datum(2024, 12, 31),
            zugangsdatum: datum(2025, 11, 10),
            wohnflaeche: 70,
            vorauszahlungenGeleistet: Decimal(2760),
            vorauszahlungenAbgezogen: Decimal(2760))
        context.insert(abrechnung)

        struct Zeile {
            let kategorieID: String
            let bezeichnungKey: String
            let betrag: Decimal
            var lohnanteil: Decimal?
        }

        // 70 m² × 12 Monate — Werte um die DMB-Referenzen herum gebaut.
        let zeilen: [Zeile] = [
            Zeile(kategorieID: "grundsteuer", bezeichnungKey: "demo.pos.grundsteuer",
                  betrag: Decimal(158)),
            Zeile(kategorieID: "wasser", bezeichnungKey: "demo.pos.wasser",
                  betrag: Decimal(248)),
            Zeile(kategorieID: "heizung", bezeichnungKey: "demo.pos.heizung",
                  betrag: Decimal(1064)),
            Zeile(kategorieID: "heizungswartung", bezeichnungKey: "demo.pos.heizungswartung",
                  betrag: Decimal(92), lohnanteil: Decimal(61)),
            Zeile(kategorieID: "aufzug", bezeichnungKey: "demo.pos.aufzug",
                  betrag: Decimal(184)),
            Zeile(kategorieID: "muellbeseitigung", bezeichnungKey: "demo.pos.muell",
                  betrag: Decimal(139)),
            Zeile(kategorieID: "gebaeudereinigung", bezeichnungKey: "demo.pos.reinigung",
                  betrag: Decimal(262)),
            Zeile(kategorieID: "gartenpflege", bezeichnungKey: "demo.pos.garten",
                  betrag: Decimal(118)),
            Zeile(kategorieID: "beleuchtung", bezeichnungKey: "demo.pos.strom",
                  betrag: Decimal(54)),
            Zeile(kategorieID: "schornsteinfeger", bezeichnungKey: "demo.pos.schornstein",
                  betrag: Decimal(38)),
            Zeile(kategorieID: "versicherung", bezeichnungKey: "demo.pos.versicherung",
                  betrag: Decimal(304)),
            Zeile(kategorieID: "hauswart", bezeichnungKey: "demo.pos.hauswart",
                  betrag: Decimal(322)),
            Zeile(kategorieID: "antenneKabel", bezeichnungKey: "demo.pos.kabel",
                  betrag: Decimal(84)),
            Zeile(kategorieID: "verwaltung", bezeichnungKey: "demo.pos.verwaltung",
                  betrag: Decimal(150))
        ]

        for (index, zeile) in zeilen.enumerated() {
            let position = Kostenposition(
                kategorieID: zeile.kategorieID,
                bezeichnung: NSLocalizedString(zeile.bezeichnungKey, comment: ""),
                mieteranteil: zeile.betrag,
                umlageschluessel: .wohnflaeche,
                lohnanteil: zeile.lohnanteil,
                sortOrder: index)
            position.abrechnung = abrechnung
            context.insert(position)
        }

        try? context.save()
    }
}
