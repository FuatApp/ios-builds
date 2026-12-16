import Foundation

/// §35a-Extraktor: markiert Positionen, die als haushaltsnahe Dienstleistungen oder
/// Handwerkerleistungen steuerlich begünstigt sein KÖNNEN, und summiert sie
/// (CONTENT.md Kapitel 3). Pure Funktionen, unit-testbar.
///
/// Harte Regel (BMF 09.11.2016, Rz. 39–40): Bei gemischten Positionen (Wartungen)
/// wird AUSSCHLIESSLICH ein ausgewiesener Lohnanteil übernommen — die App setzt
/// NIE eigene Pauschalquoten an. REVIEW-PENDING: Verzicht auf Pauschalquoten vom
/// Steuerberater bestätigen lassen (CONTENT.md 3.3 Nr. 2).
///
/// RDG/StBerG-Leitplanke: alle Texte „kann begünstigt sein", nie Einzelfall-Beratung;
/// Schlusshinweis-Key `para35a.disclaimer` erscheint unter jedem Ergebnis.
enum Para35aExtraktor {

    // MARK: Konstanten (§ 35a Abs. 2, 3 EStG) — REVIEW-PENDING (Rechtsstand prüfen)

    /// Ermäßigung: 20 % der Aufwendungen (beide Kategorien).
    static let ermaessigungsProzent = Decimal(string: "0.20")!
    /// Höchstbetrag der ERMÄSSIGUNG für haushaltsnahe Dienstleistungen (EUR/Jahr).
    static let maxErmaessigungHaushaltsnah = Decimal(4000)
    /// Höchstbetrag der ERMÄSSIGUNG für Handwerkerleistungen (EUR/Jahr).
    static let maxErmaessigungHandwerker = Decimal(1200)

    // MARK: Typen

    struct PositionInput: Sendable, Equatable {
        let id: UUID
        let kategorieID: String
        let bezeichnung: String
        let mieteranteil: Decimal
        /// Ausgewiesener Arbeits-/Lohnkostenanteil (nur dieser darf bei gemischten
        /// Positionen angesetzt werden).
        let lohnanteil: Decimal?
    }

    struct Posten: Sendable, Equatable {
        let positionID: UUID
        let bezeichnung: String
        /// Ansetzbarer Betrag in EUR.
        let betrag: Decimal
        /// Zusätzlicher Hinweis (z. B. Gehweg/Fahrbahn beim Winterdienst).
        let hinweisKey: String?
    }

    struct Ergebnis: Sendable, Equatable {
        /// Haushaltsnahe Dienstleistungen (§ 35a Abs. 2) — Anlage-Zeile „haushaltsnahe
        /// Dienstleistungen".
        let haushaltsnah: [Posten]
        /// Handwerkerleistungen (§ 35a Abs. 3).
        let handwerker: [Posten]
        /// Gemischte Positionen OHNE ausgewiesenen Lohnanteil: nicht ansetzbar,
        /// Aufschlüsselung beim Vermieter erbitten (Musterhinweis in der App).
        let ohneLohnanteil: [Posten]

        var summeHaushaltsnah: Decimal {
            haushaltsnah.reduce(Decimal(0)) { $0 + $1.betrag }
        }
        var summeHandwerker: Decimal {
            handwerker.reduce(Decimal(0)) { $0 + $1.betrag }
        }

        /// Beispielrechnung (keine Zusage!): 20 % der Summen, gedeckelt auf die
        /// gesetzlichen Höchstbeträge. Anzeige IMMER als „Beispielrechnung" markiert.
        var beispielErmaessigung: Decimal {
            let hhn = min(summeHaushaltsnah * ermaessigungsProzent,
                          maxErmaessigungHaushaltsnah)
            let hw = min(summeHandwerker * ermaessigungsProzent,
                         maxErmaessigungHandwerker)
            return hhn + hw
        }

        var istLeer: Bool {
            haushaltsnah.isEmpty && handwerker.isEmpty && ohneLohnanteil.isEmpty
        }
    }

    // MARK: Extraktion

    static func extrahiere(positionen: [PositionInput]) -> Ergebnis {
        var haushaltsnah: [Posten] = []
        var handwerker: [Posten] = []
        var ohneLohnanteil: [Posten] = []

        for position in positionen {
            guard position.mieteranteil > 0,
                  let kategorie = BetrKVKatalog.kategorie(id: position.kategorieID) else {
                continue
            }
            switch kategorie.para35a {
            case .haushaltsnah:
                // Reine Dienstleistung → i. d. R. 100 % Arbeitskosten (CONTENT.md 3.3 2a).
                haushaltsnah.append(Posten(positionID: position.id,
                                           bezeichnung: position.bezeichnung,
                                           betrag: position.mieteranteil,
                                           hinweisKey: nil))
            case .haushaltsnahTeilweise:
                // Gehweg begünstigt, Fahrbahn nicht — als begünstigt vorschlagen,
                // mit Hinweis (BMF-Fassung 01.09.2021).
                haushaltsnah.append(Posten(positionID: position.id,
                                           bezeichnung: position.bezeichnung,
                                           betrag: position.mieteranteil,
                                           hinweisKey: "para35a.hinweis.gehweg"))
            case .handwerker:
                // Voll begünstigt (Schornsteinfeger inkl. Messung, BFH VI R 1/13).
                handwerker.append(Posten(positionID: position.id,
                                         bezeichnung: position.bezeichnung,
                                         betrag: position.mieteranteil,
                                         hinweisKey: nil))
            case .handwerkerNurMitLohnanteil:
                if let lohn = position.lohnanteil, lohn > 0 {
                    // Nur der ausgewiesene Lohnanteil, gedeckelt auf den Mieteranteil.
                    handwerker.append(Posten(positionID: position.id,
                                             bezeichnung: position.bezeichnung,
                                             betrag: min(lohn, position.mieteranteil),
                                             hinweisKey: "para35a.hinweis.lohnanteil"))
                } else {
                    ohneLohnanteil.append(Posten(positionID: position.id,
                                                 bezeichnung: position.bezeichnung,
                                                 betrag: position.mieteranteil,
                                                 hinweisKey: "para35a.hinweis.aufschluesselung"))
                }
            case .einzelfall:
                // Begünstigt, Kategorie offen (Anlage 1) — konservativ als
                // haushaltsnah führen, mit Hinweis.
                haushaltsnah.append(Posten(positionID: position.id,
                                           bezeichnung: position.bezeichnung,
                                           betrag: position.mieteranteil,
                                           hinweisKey: "para35a.hinweis.einzelfall"))
            case .nein:
                continue
            }
        }

        return Ergebnis(haushaltsnah: haushaltsnah,
                        handwerker: handwerker,
                        ohneLohnanteil: ohneLohnanteil)
    }
}
