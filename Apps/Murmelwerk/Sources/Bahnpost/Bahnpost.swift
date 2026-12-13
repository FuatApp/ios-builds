import Foundation
import MurmelCore

/// Bahnpost: eine Bahn aus dem Freien Bauen reist als Link. Kein Server, kein Konto; die ganze Bahn steht
/// hinter dem „#“, und diesen Teil einer Adresse schickt kein Browser an die Webseite.
///
///   https://fuatapp.github.io/appsjedewoche-legal/murmelwerk/b.html#<Brief>   zum Verschicken (überall antippbar)
///   murmelwerk://bahn/<Brief>                                                 öffnet die App
enum Bahnpost {
    static let schema = "murmelwerk"
    static let schalter = "bahn"
    static let webseite = "https://fuatapp.github.io/appsjedewoche-legal/murmelwerk/b.html"

    /// Was beim Öffnen eines Links herauskommt.
    enum Zustellung: Equatable {
        case bahn([Setzling])
        case mangel(Bahnbrief.Mangel)
    }

    static func adresse(_ teile: [Setzling]) -> URL? {
        Bahnbrief.schreiben(teile).flatMap { URL(string: webseite + "#" + $0) }
    }

    /// `nil`, wenn die Adresse gar nicht an die Bahnpost gerichtet ist; sonst Bahn oder Mangel.
    static func oeffnen(_ adresse: URL) -> Zustellung? {
        guard let teile = URLComponents(url: adresse, resolvingAgainstBaseURL: false) else { return nil }
        var brief: String
        if teile.scheme?.lowercased() == schema {
            guard teile.host?.lowercased() == schalter else { return nil }
            brief = teile.path
            if brief.hasPrefix("/") { brief.removeFirst() }
        } else {
            var ohneAnhang = teile
            ohneAnhang.fragment = nil
            ohneAnhang.query = nil
            guard ohneAnhang.string == webseite else { return nil }
            brief = teile.fragment ?? ""
        }
        switch Bahnbrief.lesen(brief) {
        case .success(let bahn): return .bahn(bahn)
        case .failure(let mangel): return .mangel(mangel)
        }
    }

    /// Teile der Bahn, die im Freien Bauen zu Murmelwerk Pro gehören (in fester Reihenfolge).
    static func proTeile(_ teile: [Setzling]) -> [Bauteil] {
        let gratis = Set(Bauteil.werkbankSatz)
        let benutzt = Set(teile.map(\.teil))
        return Bauteil.allCases.filter { benutzt.contains($0) && !gratis.contains($0) }
    }

    static func ohneProTeile(_ teile: [Setzling]) -> [Setzling] {
        teile.filter { Bauteil.werkbankSatz.contains($0.teil) }
    }
}

/// Was gerade im Vorspiel liegt (Schicht über allem, siehe `Vorspiel`).
struct Vorspielstueck: Identifiable, Equatable {
    enum Herkunft: Equatable {
        case post
        case regal(UUID)
    }

    enum Inhalt: Equatable {
        case bahn([Setzling])
        case mangel(Bahnbrief.Mangel)
    }

    let id = UUID()
    let herkunft: Herkunft
    let inhalt: Inhalt
}
