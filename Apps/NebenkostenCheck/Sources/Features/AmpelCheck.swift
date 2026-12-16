import Foundation

/// Plausibilitäts-Ampel: EUR/m²/Monat je Position gegen die DMB-Referenzwerte
/// (CONTENT.md Kapitel 2.4 inkl. aller Sonderregeln/Overrides). Pure Funktionen.
///
/// RDG-Leitplanke: Die Ampel ist ein ANHALTSPUNKT („wo genaueres Hinsehen sinnvoll
/// ist"), nie ein Fehler-Urteil — Pflicht-Hinweistext `ampel.pflichthinweis`
/// erscheint bei jedem Ergebnis (BGH VIII ZR 340/10).
enum AmpelCheck {

    // MARK: Schwellen (CONTENT.md 2.4) — alle REVIEW-PENDING

    /// Grün bis 125 % des Referenzwerts. REVIEW-PENDING: StB-Abnahme (Alternative 150 %).
    static let gruenFaktor = Decimal(string: "1.25")!
    /// Rot über 200 % des Referenzwerts. REVIEW-PENDING: StB-Abnahme (Alternative 250 %).
    static let rotFaktor = Decimal(2)
    /// Bagatellgrenze: absolute Abweichung < 0,05 EUR/m²/Monat → nie schlechter als Grün.
    /// REVIEW-PENDING: Grenze abnicken.
    static let bagatellgrenze = Decimal(string: "0.05")!
    /// Heizungs-Fallback ohne Energieträger (CONTENT.md Override 1):
    /// Grün ≤ 1,65 (= 1,32 + 25 %), Gelb ≤ 2,18 (obere DMB-Bandbreite), Rot > 2,18.
    /// REVIEW-PENDING: Fallback-Grenzen abnicken; Heizspiegel-Stufen je Energieträger
    /// (Vier-Stufen-Mapping) sind bewusst NICHT verbaut, bis die Spannen für
    /// Erdgas/Pellets nachgetragen sind.
    static let heizungGruenBis = Decimal(string: "1.65")!
    static let heizungGelbBis = Decimal(string: "2.18")!
    /// Hauswart-Referenz, wenn Reinigung/Garten/Winterdienst SEPARAT abgerechnet
    /// werden (DMB weist zwei Werte aus; Override 3).
    static let hauswartReferenzSeparat = Decimal(string: "0.21")!
    /// Stichtag Ende „Nebenkostenprivileg" Kabel-TV (§ 230 Abs. 5 TKG; Override 2).
    static let kabelStichtagKomponenten = DateComponents(year: 2024, month: 6, day: 30)
    /// Grundsteuer: ab Abrechnungsjahr 2025 gilt neues Recht → Ampel auf Gelb
    /// deckeln (Override 6). REVIEW-PENDING: entfernen, sobald DMB-Werte AJ 2025 da sind.
    static let grundsteuerReformAb = 2025

    // MARK: Typen

    enum Stufe: String, Sendable, Equatable, Comparable {
        case gruen, gelb, rot

        private var rang: Int {
            switch self {
            case .gruen: return 0
            case .gelb: return 1
            case .rot: return 2
            }
        }
        static func < (lhs: Stufe, rhs: Stufe) -> Bool { lhs.rang < rhs.rang }

        var titelKey: String { "ampel.stufe.\(rawValue)" }
    }

    struct PositionInput: Sendable, Equatable {
        let id: UUID
        let kategorieID: String
        let bezeichnung: String
        let mieteranteil: Decimal
    }

    struct Ergebnis: Sendable, Equatable {
        let positionID: UUID
        let kategorieID: String
        let bezeichnung: String
        let mieteranteil: Decimal
        /// Berechneter Wert in EUR/m²/Monat.
        let eurProQmMonat: Decimal
        /// Angesetzter Referenzwert (nach Overrides); `nil` = keine Ampel möglich.
        let referenzwert: Decimal?
        /// `nil` = kein Referenzwert publiziert → neutraler „keine Vergleichsbasis"-Eintrag.
        let stufe: Stufe?
        /// Zusätzliche Hinweis-Keys (Kabel-Stichtag, Hauswart-Doppel, Grundsteuer-Reform,
        /// Wasser-Kombiwert, Heizungs-Verbrauchshinweis).
        let hinweisKeys: [String]
    }

    struct Gesamtergebnis: Sendable, Equatable {
        let einzel: [Ergebnis]
        /// Gesamt-Check (Override 4): Summe aller Positionen vs. DMB-Obergrenze.
        let gesamtEurProQmMonat: Decimal
        let gesamtStufe: Stufe
        let gesamtHinweisKeys: [String]
    }

    // MARK: Prüfung

    /// Ampel für alle Positionen einer Abrechnung.
    /// - Parameters:
    ///   - wohnflaeche: m² (> 0, sonst keine sinnvolle Rechnung — Aufrufer validiert).
    ///   - monate: Abrechnungsmonate (aus `FormalCheck.abrechnungsmonate`).
    ///   - zeitraumEnde: für Stichtags-Overrides (Kabel, Grundsteuer-Reform).
    static func pruefe(positionen: [PositionInput],
                       wohnflaeche: Double,
                       monate: Int,
                       zeitraumEnde: Date,
                       calendar: Calendar) -> Gesamtergebnis {
        let flaeche = Decimal(max(1.0, wohnflaeche))
        let monateDecimal = Decimal(max(1, monate))
        let abrechnungsjahr = calendar.component(.year, from: zeitraumEnde)
        let kabelStichtag = calendar.date(from: kabelStichtagKomponenten)

        let vorhandeneKategorien = Set(positionen.map(\.kategorieID))
        // Override 3: läuft Reinigung/Garten/Winterdienst separat, gilt für den
        // Hauswart der niedrigere Referenzwert + Doppelerfassungs-Hinweis.
        let hauswartDoppelVerdacht = !vorhandeneKategorien
            .isDisjoint(with: ["gebaeudereinigung", "gartenpflege", "winterdienst"])

        var einzel: [Ergebnis] = []
        var gesamtSumme = Decimal(0)

        for position in positionen {
            gesamtSumme += position.mieteranteil
            guard let kategorie = BetrKVKatalog.kategorie(id: position.kategorieID),
                  kategorie.umlagestatus == .umlagefaehig
                    || kategorie.umlagestatus == .nurWennVereinbart else {
                // Nicht-umlagefähige Klassiker laufen über den UmlageCheck,
                // eine Preis-Ampel wäre dort irreführend.
                continue
            }

            let wert = teile(position.mieteranteil, durch: flaeche * monateDecimal)
            var hinweise: [String] = []
            var referenz = kategorie.referenzwert
            var stufe: Stufe?

            // Override 3: Hauswart-Referenzwert absenken.
            if kategorie.id == "hauswart", hauswartDoppelVerdacht {
                referenz = hauswartReferenzSeparat
                hinweise.append("ampel.hinweis.hauswartDoppel")
            }

            if kategorie.istHeizungsart {
                // Override 1: Heizung/Warmwasser mit festen Fallback-Bändern.
                stufe = wert <= heizungGruenBis ? .gruen : (wert <= heizungGelbBis ? .gelb : .rot)
                hinweise.append("ampel.hinweis.heizungVerbrauch")
                referenz = kategorie.referenzwert
            } else if let ref = referenz, ref > 0 {
                // Self. nötig — die lokale Variable `stufe` verschattet sonst die statische Funktion.
                stufe = Self.stufe(wert: wert, referenz: ref)
            }

            // Override 2: Kabel-TV nach dem 30.06.2024 → immer Rot mit Spezialtext.
            if kategorie.id == "antenneKabel",
               let stichtag = kabelStichtag,
               calendar.startOfDay(for: zeitraumEnde) > calendar.startOfDay(for: stichtag) {
                stufe = .rot
                hinweise.append("ampel.hinweis.kabelTV")
            }

            // Override 6: Grundsteuer ab AJ 2025 auf Gelb deckeln (Reform-Sprünge
            // sind rechtmäßig, Rot wäre irreführend).
            if kategorie.id == "grundsteuer", abrechnungsjahr >= grundsteuerReformAb {
                if let s = stufe, s > .gelb { stufe = .gelb }
                hinweise.append("ampel.hinweis.grundsteuerReform")
            }

            // Kombiwert-Hinweis: Wasser-Referenz enthält Abwasser.
            if kategorie.id == "wasser", vorhandeneKategorien.contains("entwaesserung") {
                hinweise.append("ampel.hinweis.wasserKombi")
            }

            einzel.append(Ergebnis(positionID: position.id,
                                   kategorieID: position.kategorieID,
                                   bezeichnung: position.bezeichnung,
                                   mieteranteil: position.mieteranteil,
                                   eurProQmMonat: wert,
                                   referenzwert: referenz,
                                   stufe: stufe,
                                   hinweisKeys: hinweise))
        }

        // Override 4: Gesamt-Check gegen die DMB-Obergrenze 3,68.
        let gesamtWert = teile(gesamtSumme, durch: flaeche * monateDecimal)
        var gesamtStufe: Stufe = .gruen
        var gesamtHinweise: [String] = []
        if gesamtWert > BetrKVKatalog.gesamtObergrenze {
            gesamtStufe = .gelb
            gesamtHinweise.append("ampel.hinweis.gesamtHoch")
        }
        let schlechtesteEinzelstufe = einzel.compactMap(\.stufe).max() ?? .gruen
        if schlechtesteEinzelstufe > gesamtStufe { gesamtStufe = schlechtesteEinzelstufe }

        return Gesamtergebnis(einzel: einzel,
                              gesamtEurProQmMonat: gesamtWert,
                              gesamtStufe: gesamtStufe,
                              gesamtHinweisKeys: gesamtHinweise)
    }

    // MARK: Helfer

    /// Standard-Ampel mit Bagatellgrenze (Override 5).
    /// Bagatell inklusiv (≤): das CONTENT.md-Beispiel „Schornsteinfeger 0,09 statt
    /// 0,04" (Abweichung exakt 0,05) soll Grün bleiben.
    static func stufe(wert: Decimal, referenz: Decimal) -> Stufe {
        if wert - referenz <= bagatellgrenze { return .gruen }
        if wert <= referenz * gruenFaktor { return .gruen }
        if wert <= referenz * rotFaktor { return .gelb }
        return .rot
    }

    /// Decimal-Division mit Rundung auf 4 Nachkommastellen (Anzeige rundet weiter).
    static func teile(_ zaehler: Decimal, durch nenner: Decimal) -> Decimal {
        guard nenner != 0 else { return 0 }
        var ergebnis = Decimal()
        var z = zaehler
        var n = nenner
        NSDecimalDivide(&ergebnis, &z, &n, .plain)
        var gerundet = Decimal()
        NSDecimalRound(&gerundet, &ergebnis, 4, .plain)
        return gerundet
    }
}
