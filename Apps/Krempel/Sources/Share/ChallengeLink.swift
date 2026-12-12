import Foundation
import KrempelCore

/// Herausforderung per Link, ohne Server: alles, was der Markt braucht, steht im Link selbst (Seed, Händler, Stufe,
/// Stand-Ausbauten, Gratis-/Pro-Bestand) plus der Erlös, den es zu schlagen gilt. Kein Konto, keine Kennung des
/// Geräts, keine Auswertung: der Link wird nur auf dem Gerät gelesen.
///
/// Zwei Formen, gleicher Inhalt:
///  - `krempel://challenge?v=1&s=…`  öffnet die App direkt (URL-Schema in project.yml)
///  - `https://fuatapp.github.io/appsjedewoche-legal/krempel/c.html?v=1&s=…`  statische Seite, leitet auf das
///    Schema weiter oder zeigt den App-Store-Link. Messenger machen nur https-Links anklickbar.
struct ChallengeLink: Codable, Equatable {
    let seed: UInt64
    let merchant: String
    let difficulty: Int
    /// Lauf zog nur aus dem Gratis-Bestand (Gratisversion oder selbst eine Gratis-Herausforderung).
    let freePool: Bool
    let upgrades: [String]
    /// Erlös des Absenders.
    let target: Int

    static let scheme = "krempel"
    static let host = "challenge"
    static let webPage = URL(string: "https://fuatapp.github.io/appsjedewoche-legal/krempel/c.html")!
    static let maxTarget = 99_999_999

    init(seed: UInt64, merchant: String, difficulty: Int, freePool: Bool, upgrades: [String], target: Int) {
        self.seed = seed
        self.merchant = merchant
        self.difficulty = difficulty
        self.freePool = freePool
        self.upgrades = upgrades
        self.target = target
    }

    /// Herausforderung aus einem beendeten Lauf.
    init(run: RunState) {
        self.init(seed: run.seed, merchant: run.merchantId, difficulty: run.difficulty,
                  freePool: !run.drawsFromFullPool, upgrades: run.upgrades,
                  target: min(max(run.earned, 0), Self.maxTarget))
    }

    // MARK: Schreiben

    var queryItems: [URLQueryItem] {
        var items = [
            URLQueryItem(name: "v", value: "1"),
            URLQueryItem(name: "s", value: String(seed)),
            URLQueryItem(name: "m", value: merchant),
            URLQueryItem(name: "d", value: String(difficulty)),
            URLQueryItem(name: "f", value: freePool ? "1" : "0"),
            URLQueryItem(name: "t", value: String(target))
        ]
        if !upgrades.isEmpty {
            items.append(URLQueryItem(name: "u", value: upgrades.joined(separator: ",")))
        }
        return items
    }

    /// Öffnet die App direkt.
    var appURL: URL {
        var c = URLComponents()
        c.scheme = Self.scheme
        c.host = Self.host
        c.queryItems = queryItems
        return c.url!
    }

    /// Anklickbarer Link für Nachrichten.
    var webURL: URL {
        var c = URLComponents(url: Self.webPage, resolvingAgainstBaseURL: false)!
        c.queryItems = queryItems
        return c.url!
    }

    /// Lesbare Marktnummer für die Karte („K-3F9A2C“), Basis 36.
    var code: String { Self.code(seed: seed) }

    static func code(seed: UInt64) -> String {
        "K-" + String(seed, radix: 36, uppercase: true)
    }

    // MARK: Lesen

    /// Liest beide Formen. Alles Unbekannte oder Unplausible → nil (kein Absturz, kein halber Lauf).
    init?(url: URL) {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let isApp = c.scheme == Self.scheme && c.host == Self.host
        let isWeb = c.scheme == "https" && c.host == Self.webPage.host && c.path == Self.webPage.path
        guard isApp || isWeb else { return nil }
        var q: [String: String] = [:]
        for item in c.queryItems ?? [] {
            if let v = item.value, q[item.name] == nil { q[item.name] = v }
        }
        guard q["v"] == "1",
              let s = q["s"], s.count <= 20, let seed = UInt64(s), seed > 0,
              let m = q["m"], Self.isToken(m),
              let dText = q["d"], let d = Int(dText), (1 ... 10).contains(d),
              let fText = q["f"], fText == "0" || fText == "1",
              let tText = q["t"], tText.count <= 8, let t = Int(tText), t >= 0
        else { return nil }
        var ups: [String] = []
        if let u = q["u"], !u.isEmpty {
            let parts = u.split(separator: ",").map(String.init)
            guard parts.count <= 8, parts.allSatisfy(Self.isToken) else { return nil }
            ups = parts
        }
        self.init(seed: seed, merchant: m, difficulty: d, freePool: fText == "1", upgrades: ups, target: t)
    }

    /// Kennungen aus dem Katalog: Kleinbuchstaben, Ziffern, Punkt, Unterstrich; höchstens 32 Zeichen.
    private static func isToken(_ s: String) -> Bool {
        guard !s.isEmpty, s.count <= 32 else { return false }
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789_.")
        return s.allSatisfy { allowed.contains($0) }
    }
}

/// Wer eine Herausforderung so spielen kann, wie sie gestellt wurde (reine Regeln, Tests/AppShareTests.swift).
enum ChallengeRules {
    /// Gegen den Katalog geprüft: unbekannter Händler → nil, unbekannte Ausbauten fallen weg.
    static func sanitized(_ link: ChallengeLink, catalog: Catalog) -> ChallengeLink? {
        guard catalog.merchants.contains(where: { $0.id == link.merchant }) else { return nil }
        let known = Set(catalog.upgrades.map(\.id))
        var seen = Set<String>()
        let ups = link.upgrades.filter { known.contains($0) && seen.insert($0).inserted }
        return ChallengeLink(seed: link.seed, merchant: link.merchant, difficulty: link.difficulty,
                             freePool: link.freePool, upgrades: ups, target: link.target)
    }

    /// Braucht Pro: Pro-Händler, Stufe über 1 oder Markt mit Pro-Stücken. Sonst wäre es nicht derselbe Markt.
    static func needsPro(_ link: ChallengeLink, catalog: Catalog) -> Bool {
        let merchantFree = catalog.merchants.first(where: { $0.id == link.merchant })?.free ?? false
        return !merchantFree || link.difficulty > 1 || !link.freePool
    }

    static func playable(_ link: ChallengeLink, pro: Bool, catalog: Catalog) -> Bool {
        pro || !needsPro(link, catalog: catalog)
    }

    /// Ergebnis gegen das Ziel: geschlagen bei mehr Erlös (Gleichstand zählt nicht).
    static func beaten(earned: Int, target: Int) -> Bool { earned > target }
}
