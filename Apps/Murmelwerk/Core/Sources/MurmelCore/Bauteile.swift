import Foundation

/// Die acht Bauteile. Rohwerte = Schlüssel in den Level-Dateien (tools/murmel_sim.py).
public enum Bauteil: String, Codable, CaseIterable, Sendable, Hashable {
    case rampe, bogen, trichter, wippe, trampolin, weiche, band, klangbrett

    /// Teile der Gratisversion im Freien Bauen.
    public static let werkbankSatz: [Bauteil] = [.rampe, .bogen, .trichter, .trampolin]
}

/// Oberfläche einer Kante; bestimmt Stoß und Gleiten.
public enum Stoff: String, Codable, Sendable {
    case holz, messing, klang, klappe, brett, feder, band

    /// (Stoßzahl, Gleitverlust je Kontaktschritt) — gleiche Zahlen wie STOFF in murmel_sim.py.
    var stossUndGleiten: (Double, Double) {
        switch self {
        case .holz: return (0.30, 0.0006)
        case .messing: return (0.45, 0.0004)
        case .klang: return (0.40, 0.0006)
        case .klappe: return (0.25, 0.0008)
        case .brett: return (0.25, 0.0006)
        case .feder, .band: return (0.0, 0.0)
        }
    }
}

/// Drehung in 15°-Schritten ohne Winkelfunktionen: feste Tafel, in Python identisch.
public enum Drehtafel {
    static let c15 = 0.9659258262890683
    static let s15 = 0.25881904510252074
    static let c30 = 0.8660254037844387
    static let c45 = 0.7071067811865476

    /// werte[k] = (cos, sin) von k·15°.
    public static let werte: [(Double, Double)] = {
        let viertel: [(Double, Double)] = [(1.0, 0.0), (c15, s15), (c30, 0.5), (c45, c45), (0.5, c30), (s15, c15)]
        var alle = viertel
        for (c, s) in viertel { alle.append((-s, c)) }
        for (c, s) in alle { alle.append((-c, -s)) }
        return alle
    }()

    public static func drehe(_ x: Double, _ y: Double, _ k: Int) -> (Double, Double) {
        let (c, s) = werte[((k % 24) + 24) % 24]
        return (x * c - y * s, x * s + y * c)
    }
}

/// Ein Teil auf dem Brett: Art, Ankerpunkt (Rasterpunkt), Drehung 0…23, Ton (Klangbrett), Lage (Wippe/Weiche).
public struct Setzling: Codable, Hashable, Sendable {
    public var teil: Bauteil
    public var x: Double
    public var y: Double
    public var dreh: Int
    public var ton: Int?
    public var kipp: Int?

    public init(teil: Bauteil, x: Double, y: Double, dreh: Int, ton: Int? = nil, kipp: Int? = nil) {
        self.teil = teil
        self.x = x
        self.y = y
        self.dreh = dreh
        self.ton = ton
        self.kipp = kipp
    }
}

/// Lokale Geometrie der Teile (Anker im Ursprung, vor der Drehung).
public enum Teilform {
    struct Strich {
        let a: (Double, Double)
        let b: (Double, Double)
        let stoff: Stoff
    }

    static let bogenPunkte: [(Double, Double)] = (12...18).map { k in
        let (c, s) = Drehtafel.werte[k]
        return (20.0 + 40.0 * c, 20.0 + 40.0 * s)
    }

    static func striche(_ teil: Bauteil) -> [Strich] {
        switch teil {
        case .rampe: return [Strich(a: (-40.0, 0.0), b: (40.0, 0.0), stoff: .holz)]
        case .bogen: return (0..<6).map { Strich(a: bogenPunkte[$0], b: bogenPunkte[$0 + 1], stoff: .holz) }
        case .trichter:
            return [Strich(a: (-40.0, 30.0), b: (-12.0, 2.0), stoff: .holz),
                    Strich(a: (12.0, 2.0), b: (40.0, 30.0), stoff: .holz)]
        case .trampolin: return [Strich(a: (-22.0, 0.0), b: (22.0, 0.0), stoff: .feder)]
        case .band: return [Strich(a: (-40.0, 0.0), b: (40.0, 0.0), stoff: .band)]
        case .klangbrett: return [Strich(a: (-28.0, 0.0), b: (28.0, 0.0), stoff: .klang)]
        case .weiche:
            return [Strich(a: (-34.0, 28.0), b: (-12.0, 6.0), stoff: .holz),
                    Strich(a: (12.0, 6.0), b: (34.0, 28.0), stoff: .holz)]
        case .wippe: return []
        }
    }

    /// Klappe der Weiche: Lage 0 rollt nach rechts, Lage 1 nach links.
    static let klappe: [((Double, Double), (Double, Double))] = [((-16.0, -4.0), (16.0, -14.0)), ((-16.0, -14.0), (16.0, -4.0))]
    public static let wippenHalbe = 40.0
    public static let bandTempo = 150.0

    /// Weltkanten eines Teils ohne die beweglichen Stücke (Wippenbrett, Weichenklappe).
    public static func festeKanten(_ p: Setzling) -> [(Double, Double, Double, Double, Stoff)] {
        striche(p.teil).map { s in
            let (x1, y1) = Drehtafel.drehe(s.a.0, s.a.1, p.dreh)
            let (x2, y2) = Drehtafel.drehe(s.b.0, s.b.1, p.dreh)
            return (p.x + x1, p.y + y1, p.x + x2, p.y + y2, s.stoff)
        }
    }

    public static func wippenEnden(x cx: Double, y cy: Double, dreh k: Int, lage prog: Double) -> (Double, Double, Double, Double) {
        let (ux, uy) = Drehtafel.werte[((k % 24) + 24) % 24]
        let c = Drehtafel.c15
        let s = Drehtafel.s15
        let da = (ux * c - uy * s, ux * s + uy * c)
        let db = (ux * c + uy * s, -ux * s + uy * c)
        var dx = da.0 * (1.0 - prog) + db.0 * prog
        var dy = da.1 * (1.0 - prog) + db.1 * prog
        let n = (dx * dx + dy * dy).squareRoot()
        dx = dx / n
        dy = dy / n
        return (cx - dx * wippenHalbe, cy - dy * wippenHalbe, cx + dx * wippenHalbe, cy + dy * wippenHalbe)
    }

    public static func klappenEnden(_ p: Setzling, lage: Int) -> (Double, Double, Double, Double) {
        let (a, b) = klappe[lage]
        let (x1, y1) = Drehtafel.drehe(a.0, a.1, p.dreh)
        let (x2, y2) = Drehtafel.drehe(b.0, b.1, p.dreh)
        return (p.x + x1, p.y + y1, p.x + x2, p.y + y2)
    }

    /// Alles, was ein Teil je belegen kann (für Platzregeln und Zeichnung der Umrisse).
    public static func umriss(_ p: Setzling) -> [(Double, Double, Double, Double)] {
        var out = festeKanten(p).map { ($0.0, $0.1, $0.2, $0.3) }
        if p.teil == .wippe {
            for lage in [0.0, 1.0] { out.append(wippenEnden(x: p.x, y: p.y, dreh: p.dreh, lage: lage)) }
        }
        if p.teil == .weiche {
            for lage in [0, 1] { out.append(klappenEnden(p, lage: lage)) }
        }
        return out
    }
}
