import Foundation

/// Umlagefähigkeits-Check: flaggt Positionen, deren Kategorie nicht (oder nur unter
/// Voraussetzungen) auf Wohnraum-Mieter umgelegt werden kann (CONTENT.md Kap. 1 Teil B).
///
/// RDG-Leitplanke: Ergebnisse sind HINWEISE („fällt auf — kläre mit Vermieter oder
/// Mieterverein"), keine Rechtsfolgen-Aussagen. Die Texte hängen an den Keys unten.
enum UmlageCheck {

    struct PositionInput: Sendable, Equatable {
        let id: UUID
        let kategorieID: String
        let bezeichnung: String
        let mieteranteil: Decimal
    }

    enum BefundArt: String, Sendable, Equatable {
        /// Kategorie ist per Gesetz keine Betriebskostenart (§ 1 Abs. 2 BetrKV etc.).
        case nichtUmlagefaehig
        /// § 2 Nr. 17: nur umlagefähig, wenn im Mietvertrag konkret einzeln benannt.
        case nurWennVereinbart
        /// Keine gefestigte Rechtsprechung — „häufig strittig".
        case haeufigStrittig

        var hinweisKey: String {
            switch self {
            case .nichtUmlagefaehig: return "umlage.hinweis.nichtUmlagefaehig"
            case .nurWennVereinbart: return "umlage.hinweis.nurWennVereinbart"
            case .haeufigStrittig: return "umlage.hinweis.strittig"
            }
        }
    }

    struct Befund: Sendable, Equatable {
        let positionID: UUID
        let kategorieID: String
        let bezeichnung: String
        let mieteranteil: Decimal
        let art: BefundArt
    }

    /// Prüft alle Positionen gegen den Katalog. Unbekannte Kategorie-IDs werden
    /// übersprungen (defensiv — nie raten).
    static func pruefe(positionen: [PositionInput]) -> [Befund] {
        positionen.compactMap { position in
            guard let kategorie = BetrKVKatalog.kategorie(id: position.kategorieID) else {
                return nil
            }
            let art: BefundArt?
            switch kategorie.umlagestatus {
            case .umlagefaehig: art = nil
            case .nurWennVereinbart: art = .nurWennVereinbart
            case .nichtUmlagefaehig: art = .nichtUmlagefaehig
            case .haeufigStrittig: art = .haeufigStrittig
            }
            guard let art else { return nil }
            return Befund(positionID: position.id,
                          kategorieID: position.kategorieID,
                          bezeichnung: position.bezeichnung,
                          mieteranteil: position.mieteranteil,
                          art: art)
        }
    }

    /// Summe der Beträge, die auf „nicht umlagefähig" geflaggt sind — der Betrag,
    /// über den es sich zu sprechen lohnt (Paywall-/Report-Zahl, neutral formuliert).
    static func summeAuffaellig(_ befunde: [Befund]) -> Decimal {
        befunde.filter { $0.art == .nichtUmlagefaehig }
            .reduce(Decimal(0)) { $0 + $1.mieteranteil }
    }
}
