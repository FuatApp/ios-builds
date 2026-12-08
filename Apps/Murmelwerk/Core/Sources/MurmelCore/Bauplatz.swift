import Foundation

/// Platzregeln (= placement_ok in murmel_sim.py): ein Teil liegt im Brett, nicht auf der Startrinne,
/// nicht auf einer Glocke und hält 6 Einheiten Abstand zu Wänden, Schalen(öffnungen) und anderen Teilen.
public enum Bauplatz {
    public static let abstand = 6.0
    public typealias Strecke = (Double, Double, Double, Double)

    public static func erlaubt(_ p: Setzling, in plan: Bahnplan, neben gesetzt: [Setzling]) -> Bool {
        let meins = Teilform.umriss(p)
        let b = Rollwerk.breite
        let h = Rollwerk.hoehe
        for s in meins {
            for (x, y) in [(s.0, s.1), (s.2, s.3)] {
                if x < abstand || x > b - abstand || y < abstand || y > h - abstand { return false }
            }
        }
        for s in meins {
            if Rollwerk.abstand2(plan.start.x, plan.start.y, s.0, s.1, s.2, s.3) < 30.0 * 30.0 { return false }
            for g in plan.glocken where Rollwerk.abstand2(g.x, g.y, s.0, s.1, s.2, s.3) < 16.0 * 16.0 {
                return false
            }
        }
        var andere = festerUmriss(plan)
        for q in gesetzt { andere.append(contentsOf: Teilform.umriss(q)) }
        for s in meins {
            for o in andere where streckenAbstand2(s, o) < abstand * abstand { return false }
        }
        return true
    }

    public static func festerUmriss(_ plan: Bahnplan) -> [Strecke] {
        var out: [Strecke] = plan.waende.map { ($0.a[0], $0.a[1], $0.b[0], $0.b[1]) }
        for s in plan.schalen {
            for (a, b) in Rollwerk.schalenWaende(s) { out.append((a.0, a.1, b.0, b.1)) }
            out.append((s.x - Rollwerk.schalenHalbe, s.y + Rollwerk.schalenTiefe,
                        s.x + Rollwerk.schalenHalbe, s.y + Rollwerk.schalenTiefe))
        }
        for p in plan.fest { out.append(contentsOf: Teilform.umriss(p)) }
        return out
    }

    static func kreuz(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ cx: Double, _ cy: Double) -> Double {
        (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
    }

    public static func streckenAbstand2(_ s: Strecke, _ t: Strecke) -> Double {
        let (ax, ay, bx, by) = s
        let (cx, cy, dx, dy) = t
        let d1 = kreuz(ax, ay, bx, by, cx, cy)
        let d2 = kreuz(ax, ay, bx, by, dx, dy)
        let d3 = kreuz(cx, cy, dx, dy, ax, ay)
        let d4 = kreuz(cx, cy, dx, dy, bx, by)
        if ((d1 > 0.0 && d2 < 0.0) || (d1 < 0.0 && d2 > 0.0)) && ((d3 > 0.0 && d4 < 0.0) || (d3 < 0.0 && d4 > 0.0)) {
            return 0.0
        }
        return Swift.min(Rollwerk.abstand2(ax, ay, cx, cy, dx, dy), Rollwerk.abstand2(bx, by, cx, cy, dx, dy),
                         Rollwerk.abstand2(cx, cy, ax, ay, bx, by), Rollwerk.abstand2(dx, dy, ax, ay, bx, by))
    }

    /// Rasterpunkt (10 Einheiten) zu einer beliebigen Brettposition.
    public static func einrasten(_ v: Double) -> Double { (v / 10.0).rounded() * 10.0 }
}

/// Sterne eines Laufs (= judge in murmel_sim.py).
public struct Urteil: Equatable, Sendable {
    public let sterne: Int
    public let daheim: Int
    public let gesamt: Int
    public let glockenGetroffen: Int
    public let glockenGesamt: Int
    public let teile: Int
    public let melodieStimmt: Bool

    public static func faellen(_ werk: Rollwerk) -> Urteil {
        let plan = werk.plan
        var daheim = 0
        for k in werk.kugeln where k.lage == .daheim {
            let farbe = plan.schalen[k.schale].farbe
            if farbe < 0 || farbe == k.farbe { daheim += 1 }
        }
        let gesamt = plan.start.murmeln.count
        let gespielt = werk.klaenge.map(\.ton)
        let melodie = plan.melodie ?? []
        let stimmt = melodie.isEmpty || Urteil.folgt(melodie, in: gespielt)
        let grund = daheim == gesamt && stimmt
        let alleGlocken = werk.getroffeneGlocken.count == plan.glocken.count
        let teile = werk.gesetzt.count
        var sterne = 0
        if grund {
            sterne = 1
            if alleGlocken {
                sterne = 2
                if teile <= plan.par { sterne = 3 }
            }
        }
        return Urteil(sterne: sterne, daheim: daheim, gesamt: gesamt, glockenGetroffen: werk.getroffeneGlocken.count,
                      glockenGesamt: plan.glocken.count, teile: teile, melodieStimmt: stimmt)
    }

    /// Kommt `gesucht` in dieser Reihenfolge (Lücken erlaubt) in `folge` vor?
    public static func folgt(_ gesucht: [Int], in folge: [Int]) -> Bool {
        var i = 0
        for ton in folge where i < gesucht.count && ton == gesucht[i] { i += 1 }
        return i == gesucht.count
    }

    /// Ganzer Lauf ohne Zeichnung, z. B. für Tests und den Level-Gate.
    public static func pruefen(_ plan: Bahnplan, _ gesetzt: [Setzling]) -> Urteil {
        faellen(Rollwerk(plan: plan, gesetzt: gesetzt).laufen())
    }
}

/// Gestrichelte Vorschau: die Bahn der ersten Murmel für die ersten Sekunden.
public enum Flugvorschau {
    public static func bahn(_ plan: Bahnplan, _ gesetzt: [Setzling], sekunden: Double = 2.5) -> [(Double, Double)] {
        var einzeln = plan
        einzeln.start.murmeln = Array(plan.start.murmeln.prefix(1))
        let werk = Rollwerk(plan: einzeln, gesetzt: gesetzt)
        var punkte: [(Double, Double)] = []
        let grenze = Int(sekunden / Rollwerk.dt)
        while !werk.fertig && werk.schritt < grenze {
            werk.schrittVor()
            if werk.schritt % 6 == 0, let k = werk.kugeln.first, k.lebt { punkte.append((k.x, k.y)) }
        }
        return punkte
    }
}
