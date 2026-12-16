import Foundation

/// Formal-Check + Fristen-Logik (CONTENT.md Kapitel 4: R1–R4, C1–C2).
/// Pure Funktionen über injizierten Kalender → deterministisch unit-testbar.
///
/// Fristberechnung nach §§ 187 Abs. 1, 188 Abs. 2, 3 BGB: Ereignistag zählt nicht mit;
/// Fristende = Ablauf des entsprechenden Tages im letzten Monat; fehlt der Tag
/// (29.02.), gilt der Monatsletzte — genau das leistet `Calendar.date(byAdding:)`
/// mit Monats-Arithmetik.
/// REVIEW-PENDING: bewusst KEINE Wochenend-/Feiertagsverlängerung (§ 193 BGB
/// umstritten, konservative Anzeige — CONTENT.md R2).
enum FormalCheck {

    struct Eingabe: Sendable, Equatable {
        let zeitraumBeginn: Date
        let zeitraumEnde: Date
        let zugangsdatum: Date
    }

    struct Ergebnis: Sendable, Equatable {
        /// R1: Zeitraum ≤ 12 Monate?
        let zeitraumOK: Bool
        /// Zeitraum plausibel (Ende nach Beginn)?
        let zeitraumPlausibel: Bool
        /// C1/R2: spätester Zugang = Ende Abrechnungszeitraum + 12 Monate.
        let vermieterFrist: Date
        /// R2: Zugang innerhalb der Vermieter-Frist?
        let vermieterFristGewahrt: Bool
        /// C2/R4: Einwendungsfrist des Mieters = Zugang + 12 Monate.
        let einwendungsfrist: Date

        /// Neutral formulierte Hinweis-Keys (RDG!) in Anzeige-Reihenfolge.
        var hinweisKeys: [String] {
            var keys: [String] = []
            if !zeitraumPlausibel {
                keys.append("formal.hinweis.zeitraumUnplausibel")
            } else if !zeitraumOK {
                // REVIEW-PENDING: Formulierung „regelmäßig unwirksam" vs. „fehlerhaft"
                // (CONTENT.md R1) — Key-Text nach StB-Review ggf. anpassen.
                keys.append("formal.hinweis.zeitraumZuLang")
            }
            if !vermieterFristGewahrt {
                // R3: Doppelaussage Nachforderung ↔ Guthaben, neutral.
                keys.append("formal.hinweis.verspaetet")
            }
            return keys
        }
    }

    /// Führt R1 + R2/C1 + R4/C2 aus.
    static func pruefe(_ eingabe: Eingabe, calendar: Calendar) -> Ergebnis {
        let beginn = calendar.startOfDay(for: eingabe.zeitraumBeginn)
        let ende = calendar.startOfDay(for: eingabe.zeitraumEnde)
        let zugang = calendar.startOfDay(for: eingabe.zugangsdatum)

        let zeitraumPlausibel = ende > beginn

        // R1: max. 12 Monate — Ende muss VOR (Beginn + 12 Monate) liegen.
        // Beispiel 01.01.–31.12.: Beginn+12M = 01.01. Folgejahr → 31.12. < 01.01. ✓
        // 01.01.–01.01. Folgejahr wären 12 Monate + 1 Tag → zu lang.
        let zeitraumOK: Bool
        if let maxEnde = calendar.date(byAdding: .month, value: 12, to: beginn) {
            zeitraumOK = zeitraumPlausibel && ende < calendar.startOfDay(for: maxEnde)
        } else {
            zeitraumOK = zeitraumPlausibel
        }

        // R2/C1: Zugang spätestens mit Ablauf des 12. Monats nach Zeitraum-Ende
        // (§ 188 Abs. 2 BGB) — „Ablauf des Tages" ⇒ Vergleich auf Tagesebene inklusiv.
        let vermieterFrist = calendar.date(byAdding: .month, value: 12, to: ende) ?? ende
        let vermieterFristGewahrt = zugang <= calendar.startOfDay(for: vermieterFrist)

        // R4/C2: Einwendungsfrist = Zugang + 12 Monate.
        let einwendungsfrist = calendar.date(byAdding: .month, value: 12, to: zugang) ?? zugang

        return Ergebnis(zeitraumOK: zeitraumOK,
                        zeitraumPlausibel: zeitraumPlausibel,
                        vermieterFrist: calendar.startOfDay(for: vermieterFrist),
                        vermieterFristGewahrt: vermieterFristGewahrt,
                        einwendungsfrist: calendar.startOfDay(for: einwendungsfrist))
    }

    /// Verbleibende volle Tage bis zum Fristende (negativ = abgelaufen).
    /// Tag-genau über `startOfDay` — Uhrzeiten spielen keine Rolle.
    static func tageVerbleibend(bis frist: Date, heute: Date, calendar: Calendar) -> Int {
        let von = calendar.startOfDay(for: heute)
        let bis = calendar.startOfDay(for: frist)
        return calendar.dateComponents([.day], from: von, to: bis).day ?? 0
    }

    /// Anzahl Abrechnungsmonate für EUR/m²/Monat (Ampel-Basis, CONTENT.md 2.4).
    /// Angebrochene Monate zählen voll; Klammer 1…12 (R1 deckelt ohnehin).
    static func abrechnungsmonate(beginn: Date, ende: Date, calendar: Calendar) -> Int {
        let von = calendar.startOfDay(for: beginn)
        let bis = calendar.startOfDay(for: ende)
        guard bis > von,
              let tagNachEnde = calendar.date(byAdding: .day, value: 1, to: bis) else {
            return 1
        }
        let comps = calendar.dateComponents([.month, .day], from: von, to: tagNachEnde)
        var monate = comps.month ?? 0
        if (comps.day ?? 0) > 0 { monate += 1 }
        return min(12, max(1, monate))
    }

    /// Vorauszahlungs-Abgleich (Fehler-Klassiker #6): weicht der abgezogene Betrag
    /// von den tatsächlich geleisteten Zahlungen ab? `nil` = nicht prüfbar.
    /// Toleranz 1 EUR gegen Rundungsdifferenzen.
    static func vorauszahlungsDifferenz(geleistet: Decimal?,
                                        abgezogen: Decimal?) -> Decimal? {
        guard let geleistet, let abgezogen else { return nil }
        let diff = geleistet - abgezogen
        let toleranz = Decimal(1)
        if diff > -toleranz && diff < toleranz { return nil }
        return diff
    }
}
