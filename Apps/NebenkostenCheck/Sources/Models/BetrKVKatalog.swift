import Foundation

// =============================================================================
// Statischer BetrKV-Katalog — die fachliche Datenbasis der App.
//
// Quelle: docs/NEBENKOSTEN-CHECK-CONTENT.md (Kapitel 1–3), Status ENTWURF.
// REVIEW-PENDING: Der GESAMTE Katalog (Erklär-/Fallen-Texte, Referenzwerte,
// §35a-Zuordnung) wartet auf den fachlichen Review durch den Steuerberater.
// Deshalb ist alles hier zentralisiert:
//   - Struktur + Zahlen: NUR in dieser Datei
//   - alle Anzeige-Texte: NUR als Lokalisierungs-Keys (`katalog.<id>.titel`,
//     `.erklaerung`, `.falle`) in Resources/de.lproj/en.lproj — nichts verstreut.
// Nach dem Review werden ausschließlich diese Datei + die Strings getauscht.
// =============================================================================

/// Umlagefähigkeits-Status einer Kategorie (RDG-neutral: die App sagt nie
/// „unzulässig", sondern „fällt auf — klären").
enum Umlagestatus: String, Sendable, Equatable {
    /// Katalogposition § 2 Nr. 1–16 BetrKV.
    case umlagefaehig
    /// § 2 Nr. 17 BetrKV — nur wenn im Mietvertrag konkret einzeln benannt.
    case nurWennVereinbart
    /// Klassiker aus § 1 Abs. 2 BetrKV (Verwaltung, Instandhaltung, …).
    case nichtUmlagefaehig
    /// Keine gefestigte BGH-Linie (z. B. Wachdienst) — als „häufig strittig" zeigen.
    case haeufigStrittig
}

/// §35a-EStG-Zuordnung einer Kategorie (CONTENT.md Kapitel 3.2, Anlage 1 BMF).
enum Para35aTyp: String, Sendable, Equatable {
    /// Haushaltsnahe Dienstleistung (§ 35a Abs. 2) — i. d. R. 100 % Arbeitskosten.
    case haushaltsnah
    /// Begünstigt mit Einschränkung (Gehweg ja / Fahrbahn nein): Winterdienst,
    /// Straßenreinigung. App schlägt als haushaltsnah vor, mit Hinweis.
    case haushaltsnahTeilweise
    /// Handwerkerleistung (§ 35a Abs. 3), voll ansetzbar (z. B. Schornsteinfeger
    /// seit BFH VI R 1/13 inkl. Messung/Feuerstättenschau).
    case handwerker
    /// Handwerkerleistung, aber nur der AUSGEWIESENE Lohnanteil übernehmbar
    /// (BMF 2016 Rz. 39–40: eigene Schätzung unzulässig — keine Pauschalquoten!).
    case handwerkerNurMitLohnanteil
    /// Begünstigt, Kategorie-Zuordnung offen (Anlage 1: „Abgrenzung im Einzelfall").
    case einzelfall
    /// Nicht begünstigt (Leistung außerhalb des Haushalts, Abgabe, Prämie, …).
    case nein
}

/// Eine Katalog-Kategorie: BetrKV-Position ODER nicht-umlagefähiger Klassiker.
/// Anzeige-Texte hängen an abgeleiteten Lokalisierungs-Keys — der Katalog selbst
/// bleibt sprachneutral.
struct BetrKVKategorie: Identifiable, Sendable, Equatable {
    let id: String
    /// Anzeige der Rechtsgrundlage, z. B. "§ 2 Nr. 1 BetrKV" (nicht lokalisiert —
    /// deutsche Norm-Zitate bleiben in beiden Sprachen identisch).
    let rechtsgrundlage: String
    /// SF-Symbol für Listen/Picker.
    let symbol: String
    let umlagestatus: Umlagestatus
    let para35a: Para35aTyp
    /// DMB-Referenzwert in EUR/m²/Monat (Betriebskostenspiegel AJ 2024,
    /// publiziert 18.12.2025). `nil` = kein Einzelwert publiziert → keine Ampel.
    /// REVIEW-PENDING: Werte jährlich mit der neuen DMB-Ausgabe aktualisieren.
    let referenzwert: Decimal?
    /// Heizung/Warmwasser laufen über die Sonder-Ampel (breitere Bänder,
    /// Preisvolatilität + Verbrauchsabhängigkeit — CONTENT.md 2.4 Override 1).
    let istHeizungsart: Bool

    init(id: String,
         rechtsgrundlage: String,
         symbol: String,
         umlagestatus: Umlagestatus,
         para35a: Para35aTyp,
         referenzwert: Decimal? = nil,
         istHeizungsart: Bool = false) {
        self.id = id
        self.rechtsgrundlage = rechtsgrundlage
        self.symbol = symbol
        self.umlagestatus = umlagestatus
        self.para35a = para35a
        self.referenzwert = referenzwert
        self.istHeizungsart = istHeizungsart
    }

    // Abgeleitete Lokalisierungs-Keys — alle Texte liegen zentral in Localizable.strings.
    var titelKey: String { "katalog.\(id).titel" }
    var erklaerungKey: String { "katalog.\(id).erklaerung" }
    var falleKey: String { "katalog.\(id).falle" }

    var titel: String { NSLocalizedString(titelKey, comment: "") }
    var erklaerung: String { NSLocalizedString(erklaerungKey, comment: "") }
    var falle: String { NSLocalizedString(falleKey, comment: "") }
}

enum BetrKVKatalog {

    // MARK: Metadaten der Referenzwerte (CONTENT.md 2.1 — im UI anzeigen!)

    /// Abrechnungsjahr, auf das sich alle Referenzwerte beziehen.
    static let referenzJahr = 2024
    /// Publikationsdatum der DMB-Ausgabe (17. Betriebskostenspiegel).
    static let referenzQuelleKey = "katalog.quelle.dmb"   // „Betriebskostenspiegel …"

    // MARK: Gesamt-Kennzahlen (CONTENT.md 2.2) — REVIEW-PENDING

    /// Ø tatsächlich gezahlte „zweite Miete" (EUR/m²/Monat, AJ 2024).
    static let gesamtDurchschnitt = Decimal(string: "2.67")!
    /// Obere Spanne aller denkbaren Kostenarten zusammen (EUR/m²/Monat, AJ 2024).
    static let gesamtObergrenze = Decimal(string: "3.68")!

    // MARK: Kategorien

    /// Umlagefähige Katalogpositionen (§ 2 Nr. 1–17 BetrKV) in Katalog-Reihenfolge.
    /// Nr. 8 ist bewusst in drei praxisnahe Zeilen zerlegt (Straßenreinigung /
    /// Müll / Winterdienst) — so stehen sie auch in echten Abrechnungen, und DMB
    /// sowie §35a behandeln sie unterschiedlich.
    /// REVIEW-PENDING: alle Referenzwerte (DMB AJ 2024) + Zerlegung von Nr. 8.
    static let umlagefaehige: [BetrKVKategorie] = [
        BetrKVKategorie(id: "grundsteuer", rechtsgrundlage: "§ 2 Nr. 1 BetrKV",
                        symbol: "building.columns", umlagestatus: .umlagefaehig,
                        para35a: .nein, referenzwert: Decimal(string: "0.18")),
        BetrKVKategorie(id: "wasser", rechtsgrundlage: "§ 2 Nr. 2 BetrKV",
                        symbol: "drop", umlagestatus: .umlagefaehig,
                        // 0,29 = DMB-Kombiwert Wasser INKL. Abwasser (AJ 2024) —
                        // REVIEW-PENDING: bei getrennten Positionen ist der Wert zu hoch
                        // gegriffen; Hinweis dazu steht im Ampel-Ergebnis.
                        para35a: .nein, referenzwert: Decimal(string: "0.29")),
        BetrKVKategorie(id: "entwaesserung", rechtsgrundlage: "§ 2 Nr. 3 BetrKV",
                        symbol: "arrow.down.to.line", umlagestatus: .umlagefaehig,
                        para35a: .nein, referenzwert: nil),
        BetrKVKategorie(id: "heizung", rechtsgrundlage: "§ 2 Nr. 4–6 BetrKV",
                        symbol: "flame", umlagestatus: .umlagefaehig,
                        para35a: .nein,
                        referenzwert: Decimal(string: "1.32"), istHeizungsart: true),
        BetrKVKategorie(id: "warmwasser", rechtsgrundlage: "§ 2 Nr. 5 BetrKV",
                        symbol: "shower", umlagestatus: .umlagefaehig,
                        para35a: .nein, referenzwert: nil, istHeizungsart: true),
        BetrKVKategorie(id: "heizungswartung", rechtsgrundlage: "§ 2 Nr. 4 BetrKV",
                        symbol: "wrench.adjustable", umlagestatus: .umlagefaehig,
                        para35a: .handwerkerNurMitLohnanteil, referenzwert: nil),
        BetrKVKategorie(id: "aufzug", rechtsgrundlage: "§ 2 Nr. 7 BetrKV",
                        symbol: "arrow.up.arrow.down.square", umlagestatus: .umlagefaehig,
                        para35a: .handwerkerNurMitLohnanteil,
                        referenzwert: Decimal(string: "0.20")),
        BetrKVKategorie(id: "strassenreinigung", rechtsgrundlage: "§ 2 Nr. 8 BetrKV",
                        symbol: "road.lanes", umlagestatus: .umlagefaehig,
                        para35a: .haushaltsnahTeilweise,
                        referenzwert: Decimal(string: "0.04")),
        BetrKVKategorie(id: "muellbeseitigung", rechtsgrundlage: "§ 2 Nr. 8 BetrKV",
                        symbol: "trash", umlagestatus: .umlagefaehig,
                        para35a: .nein, referenzwert: Decimal(string: "0.16")),
        BetrKVKategorie(id: "winterdienst", rechtsgrundlage: "§ 2 Nr. 8 BetrKV",
                        symbol: "snowflake", umlagestatus: .umlagefaehig,
                        para35a: .haushaltsnahTeilweise, referenzwert: nil),
        BetrKVKategorie(id: "gebaeudereinigung", rechtsgrundlage: "§ 2 Nr. 9 BetrKV",
                        symbol: "sparkles", umlagestatus: .umlagefaehig,
                        para35a: .haushaltsnah, referenzwert: Decimal(string: "0.21")),
        BetrKVKategorie(id: "gartenpflege", rechtsgrundlage: "§ 2 Nr. 10 BetrKV",
                        symbol: "leaf", umlagestatus: .umlagefaehig,
                        para35a: .haushaltsnah, referenzwert: Decimal(string: "0.15")),
        BetrKVKategorie(id: "beleuchtung", rechtsgrundlage: "§ 2 Nr. 11 BetrKV",
                        symbol: "lightbulb", umlagestatus: .umlagefaehig,
                        para35a: .nein, referenzwert: Decimal(string: "0.06")),
        BetrKVKategorie(id: "schornsteinfeger", rechtsgrundlage: "§ 2 Nr. 12 BetrKV",
                        symbol: "house.and.flag", umlagestatus: .umlagefaehig,
                        para35a: .handwerker, referenzwert: Decimal(string: "0.04")),
        BetrKVKategorie(id: "versicherung", rechtsgrundlage: "§ 2 Nr. 13 BetrKV",
                        symbol: "umbrella", umlagestatus: .umlagefaehig,
                        para35a: .nein, referenzwert: Decimal(string: "0.31")),
        BetrKVKategorie(id: "hauswart", rechtsgrundlage: "§ 2 Nr. 14 BetrKV",
                        symbol: "person.badge.key", umlagestatus: .umlagefaehig,
                        para35a: .haushaltsnah, referenzwert: Decimal(string: "0.37")),
        BetrKVKategorie(id: "antenneKabel", rechtsgrundlage: "§ 2 Nr. 15 BetrKV",
                        symbol: "antenna.radiowaves.left.and.right",
                        umlagestatus: .umlagefaehig,
                        para35a: .nein, referenzwert: Decimal(string: "0.07")),
        BetrKVKategorie(id: "waeschepflege", rechtsgrundlage: "§ 2 Nr. 16 BetrKV",
                        symbol: "washer", umlagestatus: .umlagefaehig,
                        para35a: .nein, referenzwert: nil),
        BetrKVKategorie(id: "ungeziefer", rechtsgrundlage: "§ 2 Nr. 9 BetrKV",
                        symbol: "ant", umlagestatus: .umlagefaehig,
                        para35a: .einzelfall, referenzwert: nil),
        BetrKVKategorie(id: "sonstige", rechtsgrundlage: "§ 2 Nr. 17 BetrKV",
                        symbol: "ellipsis.circle", umlagestatus: .nurWennVereinbart,
                        para35a: .nein, referenzwert: Decimal(string: "0.07"))
    ]

    /// Nicht-umlagefähige Klassiker (CONTENT.md Kapitel 1 Teil B) — tauchen trotzdem
    /// ständig in Abrechnungen auf; genau dafür gibt es den Umlage-Check.
    /// REVIEW-PENDING: Liste + Formulierungen (v. a. Wachdienst „häufig strittig").
    static let nichtUmlagefaehige: [BetrKVKategorie] = [
        BetrKVKategorie(id: "verwaltung", rechtsgrundlage: "§ 1 Abs. 2 Nr. 1 BetrKV",
                        symbol: "briefcase", umlagestatus: .nichtUmlagefaehig,
                        para35a: .nein),
        BetrKVKategorie(id: "instandhaltung", rechtsgrundlage: "§ 1 Abs. 2 Nr. 2 BetrKV",
                        symbol: "hammer", umlagestatus: .nichtUmlagefaehig,
                        para35a: .nein),
        BetrKVKategorie(id: "bankgebuehren", rechtsgrundlage: "§ 1 Abs. 2 Nr. 1 BetrKV",
                        symbol: "creditcard", umlagestatus: .nichtUmlagefaehig,
                        para35a: .nein),
        BetrKVKategorie(id: "portoBuero", rechtsgrundlage: "§ 1 Abs. 2 Nr. 1 BetrKV",
                        symbol: "envelope", umlagestatus: .nichtUmlagefaehig,
                        para35a: .nein),
        BetrKVKategorie(id: "leerstand", rechtsgrundlage: "BGH VIII ZR 159/05",
                        symbol: "house.slash", umlagestatus: .nichtUmlagefaehig,
                        para35a: .nein),
        BetrKVKategorie(id: "mietausfallwagnis", rechtsgrundlage: "§ 1 Abs. 2 Nr. 2 BetrKV",
                        symbol: "exclamationmark.shield", umlagestatus: .nichtUmlagefaehig,
                        para35a: .nein),
        BetrKVKategorie(id: "anschaffung", rechtsgrundlage: "BGH VIII ZR 379/20",
                        symbol: "shippingbox", umlagestatus: .nichtUmlagefaehig,
                        para35a: .nein),
        BetrKVKategorie(id: "versicherungPersoenlich", rechtsgrundlage: "§ 2 Nr. 13 BetrKV (Umkehrschluss)",
                        symbol: "umbrella.fill", umlagestatus: .nichtUmlagefaehig,
                        para35a: .nein),
        BetrKVKategorie(id: "einmalleistungen", rechtsgrundlage: "§ 1 Abs. 1 BetrKV",
                        symbol: "clock.badge.exclamationmark", umlagestatus: .nichtUmlagefaehig,
                        para35a: .nein),
        BetrKVKategorie(id: "wachdienst", rechtsgrundlage: "§ 1 Abs. 2 BetrKV / Nr. 17",
                        symbol: "shield", umlagestatus: .haeufigStrittig,
                        para35a: .haushaltsnah)
    ]

    /// Alle Kategorien (für Picker/Suche/Wissen).
    static let alle: [BetrKVKategorie] = umlagefaehige + nichtUmlagefaehige

    private static let index: [String: BetrKVKategorie] =
        Dictionary(uniqueKeysWithValues: alle.map { ($0.id, $0) })

    /// Lookup per ID — `nil` bei unbekannter/älterer ID (defensiv, nie crashen).
    static func kategorie(id: String) -> BetrKVKategorie? { index[id] }
}
