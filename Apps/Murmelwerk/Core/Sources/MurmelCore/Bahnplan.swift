import Foundation

/// Ein Level, wie es in `Resources/levels/wN-NN.json` steht (gebaut mit tools/murmel_levels.py).
public struct Bahnplan: Codable, Sendable, Identifiable, Hashable {
    public struct Startrinne: Codable, Sendable, Hashable {
        public var x: Double
        public var y: Double
        public var vx: Double
        public var vy: Double
        /// Farben der Murmeln in Startreihenfolge.
        public var murmeln: [Int]

        public init(x: Double, y: Double, vx: Double, vy: Double, murmeln: [Int]) {
            self.x = x
            self.y = y
            self.vx = vx
            self.vy = vy
            self.murmeln = murmeln
        }
    }

    public struct Wand: Codable, Sendable, Hashable {
        public var a: [Double]
        public var b: [Double]
        public var stoff: Stoff?

        public init(a: [Double], b: [Double], stoff: Stoff? = nil) {
            self.a = a
            self.b = b
            self.stoff = stoff
        }
    }

    public struct Schale: Codable, Sendable, Hashable {
        public var x: Double
        public var y: Double
        /// -1 = jede Farbe.
        public var farbe: Int

        public init(x: Double, y: Double, farbe: Int) {
            self.x = x
            self.y = y
            self.farbe = farbe
        }
    }

    public struct Glocke: Codable, Sendable, Hashable {
        public var x: Double
        public var y: Double
        public var ton: Int

        public init(x: Double, y: Double, ton: Int) {
            self.x = x
            self.y = y
            self.ton = ton
        }
    }

    public struct Vorratsteil: Codable, Sendable, Hashable {
        public var teil: Bauteil
        public var ton: Int?

        public init(teil: Bauteil, ton: Int? = nil) {
            self.teil = teil
            self.ton = ton
        }
    }

    public struct Loesungsschritt: Codable, Sendable, Hashable {
        public var vorrat: Int
        public var x: Double
        public var y: Double
        public var dreh: Int
    }

    public var id: String
    public var welt: Int
    public var nr: Int
    public var start: Startrinne
    public var waende: [Wand]
    public var schalen: [Schale]
    public var glocken: [Glocke]
    public var fest: [Setzling]
    public var vorrat: [Vorratsteil]
    public var loesung: [Loesungsschritt]
    public var par: Int
    public var melodie: [Int]?
    public var lied: String?

    public init(id: String, welt: Int, nr: Int, start: Startrinne, waende: [Wand] = [], schalen: [Schale] = [],
                glocken: [Glocke] = [], fest: [Setzling] = [], vorrat: [Vorratsteil] = [],
                loesung: [Loesungsschritt] = [], par: Int = 99, melodie: [Int]? = nil, lied: String? = nil) {
        self.id = id
        self.welt = welt
        self.nr = nr
        self.start = start
        self.waende = waende
        self.schalen = schalen
        self.glocken = glocken
        self.fest = fest
        self.vorrat = vorrat
        self.loesung = loesung
        self.par = par
        self.melodie = melodie
        self.lied = lied
    }

    /// Die hinterlegte Referenzlösung als gesetzte Teile.
    public var referenz: [Setzling] {
        loesung.map { schritt in
            let teil = vorrat[schritt.vorrat]
            return Setzling(teil: teil.teil, x: schritt.x, y: schritt.y, dreh: schritt.dreh, ton: teil.ton)
        }
    }

    /// Welcher Vorratsplatz gehört zu welchem Schritt der Referenz (für den Hinweis).
    public func vorratsIndex(fuerSchritt i: Int) -> Int { loesung[i].vorrat }
}

/// Alle Level aus dem Paket, sortiert nach Welt und Nummer.
public enum Levelregal {
    public static let alle: [Bahnplan] = {
        guard let ordner = Bundle.module.url(forResource: "levels", withExtension: nil),
              let dateien = try? FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)
        else { return [] }
        let leser = JSONDecoder()
        return dateien.filter { $0.pathExtension == "json" }
            .compactMap { try? leser.decode(Bahnplan.self, from: Data(contentsOf: $0)) }
            .sorted { ($0.welt, $0.nr) < ($1.welt, $1.nr) }
    }()

    public static func welt(_ nummer: Int) -> [Bahnplan] { alle.filter { $0.welt == nummer } }

    public static func plan(_ id: String) -> Bahnplan? { alle.first { $0.id == id } }
}
