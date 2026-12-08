import Foundation

/// Deterministische Murmelphysik mit fester Schrittweite 1/240 s.
///
/// Rechnet Operation für Operation wie `World.step` in tools/murmel_sim.py (keine Winkelfunktionen,
/// nur + − × ÷ und Wurzel), damit die dort gebauten Level hier exakt gleich laufen. Wer etwas ändert,
/// ändert beide Dateien und schreibt die Paritäts-Fixture neu (`murmel_sim.py parity`).
public final class Rollwerk {
    // MARK: Konstanten (= murmel_sim.py)
    public static let dt = 1.0 / 240.0
    public static let schwere = -980.0
    public static let radius = 8.0
    static let tempoGrenze = 1400.0
    public static let breite = 360.0
    public static let hoehe = 600.0
    public static let glockenReichweite = 20.0
    static let startAbstand = 0.8
    public static let zeitGrenze = 30.0
    static let ruheTempo = 25.0
    static let ruheZeit = 0.4
    static let klemmTempo = 8.0
    static let klemmZeit = 1.5
    public static let schalenHalbe = 22.0
    public static let schalenTiefe = 30.0
    static let wippenTempo = 4.0

    /// Eine Kante der Welt. `besitzer` = Teilindex (feste + gesetzte), −1 für Wände und Schalen.
    public struct Kante {
        public var ax, ay, bx, by: Double
        public var stoff: Stoff
        public var besitzer: Int
        /// 0 normal, 1 Wippenbrett, 2 Weichenklappe.
        public var rolle: Int
        var vax = 0.0, vay = 0.0, vbx = 0.0, vby = 0.0
        var minx = 0.0, maxx = 0.0, miny = 0.0, maxy = 0.0

        init(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ stoff: Stoff, _ besitzer: Int, rolle: Int = 0) {
            self.ax = ax
            self.ay = ay
            self.bx = bx
            self.by = by
            self.stoff = stoff
            self.besitzer = besitzer
            self.rolle = rolle
            rahmen()
        }

        mutating func rahmen() {
            minx = Swift.min(ax, bx)
            maxx = Swift.max(ax, bx)
            miny = Swift.min(ay, by)
            maxy = Swift.max(ay, by)
        }
    }

    public enum Lage: Int, Sendable {
        case rollt = 0, daheim = 1, draussen = 2, klemmt = 3
    }

    public struct Kugel {
        public var x, y, vx, vy: Double
        public let farbe: Int
        public var lebt = true
        public var lage: Lage = .rollt
        public var schale = -1
        var ruhe = 0.0
        var klemm = 0.0
        var glocken = Set<Int>()
        var beruehrt = Set<Int>()
        var kuehl: [Int: Double] = [:]
    }

    /// Ein Ton: Schrittnummer, Tonstufe, Quelle (Teilindex oder 1000 + Glockenindex).
    public struct Klang: Equatable, Sendable {
        public let schritt: Int
        public let ton: Int
        public let quelle: Int
    }

    private struct Wippe { var lage: Double; var ziel: Double; let kante: Int }
    private struct Klappe { var lage: Int; var scharf: Bool; let kante: Int }
    private struct Treffer: Hashable, Comparable {
        let besitzer: Int
        let kante: Int
        static func < (l: Treffer, r: Treffer) -> Bool { (l.besitzer, l.kante) < (r.besitzer, r.kante) }
    }

    public let plan: Bahnplan
    public let gesetzt: [Setzling]
    public private(set) var teile: [Setzling]
    public private(set) var kanten: [Kante] = []
    public private(set) var kugeln: [Kugel] = []
    public private(set) var klaenge: [Klang] = []
    public private(set) var getroffeneGlocken = Set<Int>()
    public private(set) var schritt = 0
    public private(set) var zeit = 0.0
    public private(set) var fertig = false

    private var warteschlange: [Int]
    private var naechsterStart = 0.0
    private let startpunkt: (Double, Double, Double, Double)
    private var toene: [Int: Int] = [:]
    private var wippen: [Int: Wippe] = [:]
    private var klappen: [Int: Klappe] = [:]
    let glockenListe: [(Double, Double, Int)]
    let schalenListe: [(Double, Double, Int)]

    public init(plan: Bahnplan, gesetzt: [Setzling]) {
        self.plan = plan
        self.gesetzt = gesetzt
        startpunkt = (plan.start.x, plan.start.y, plan.start.vx, plan.start.vy)
        warteschlange = plan.start.murmeln
        teile = plan.fest + gesetzt
        glockenListe = plan.glocken.map { ($0.x, $0.y, $0.ton) }
        schalenListe = plan.schalen.map { ($0.x, $0.y, $0.farbe) }
        for w in plan.waende {
            kanten.append(Kante(w.a[0], w.a[1], w.b[0], w.b[1], w.stoff ?? .holz, -1))
        }
        for s in plan.schalen {
            for (a, b) in Rollwerk.schalenWaende(s) {
                kanten.append(Kante(a.0, a.1, b.0, b.1, .messing, -1))
            }
        }
        for (i, p) in teile.enumerated() {
            if p.teil == .klangbrett { toene[i] = p.ton ?? 0 }
            for k in Teilform.festeKanten(p) {
                kanten.append(Kante(k.0, k.1, k.2, k.3, k.4, i))
            }
            if p.teil == .wippe {
                let lage = Double(p.kipp ?? 0)
                let e = Teilform.wippenEnden(x: p.x, y: p.y, dreh: p.dreh, lage: lage)
                kanten.append(Kante(e.0, e.1, e.2, e.3, .brett, i, rolle: 1))
                wippen[i] = Wippe(lage: lage, ziel: lage, kante: kanten.count - 1)
            }
            if p.teil == .weiche {
                let lage = p.kipp ?? 0
                let e = Teilform.klappenEnden(p, lage: lage)
                kanten.append(Kante(e.0, e.1, e.2, e.3, .klappe, i, rolle: 2))
                klappen[i] = Klappe(lage: lage, scharf: false, kante: kanten.count - 1)
            }
        }
    }

    static func schalenWaende(_ s: Bahnplan.Schale) -> [((Double, Double), (Double, Double))] {
        let h = schalenHalbe
        return [((s.x - h, s.y + schalenTiefe), (s.x - h, s.y)),
                ((s.x - h, s.y), (s.x + h, s.y)),
                ((s.x + h, s.y), (s.x + h, s.y + schalenTiefe))]
    }

    /// Wippen-Lage 0…1 je Teilindex (für die Zeichnung).
    public func wippenLage(_ teil: Int) -> Double? { wippen[teil]?.lage }

    // MARK: Schritt

    public func schritte(_ n: Int) {
        for _ in 0..<n where !fertig { schrittVor() }
    }

    @discardableResult
    public func laufen() -> Rollwerk {
        while !fertig { schrittVor() }
        return self
    }

    public func schrittVor() {
        let r = Rollwerk.radius
        let dt = Rollwerk.dt
        // 1. neue Murmel
        if !warteschlange.isEmpty && zeit >= naechsterStart - 1e-9 {
            let (x, y, vx, vy) = startpunkt
            kugeln.append(Kugel(x: x, y: y, vx: vx, vy: vy, farbe: warteschlange.removeFirst()))
            naechsterStart = naechsterStart + Rollwerk.startAbstand
        }
        // 2. bewegte Teile
        for i in wippen.keys.sorted() {
            guard var w = wippen[i] else { continue }
            let p = teile[i]
            if w.lage < w.ziel {
                w.lage = Swift.min(w.ziel, w.lage + Rollwerk.wippenTempo * dt)
            } else if w.lage > w.ziel {
                w.lage = Swift.max(w.ziel, w.lage - Rollwerk.wippenTempo * dt)
            }
            wippen[i] = w
            let e = Teilform.wippenEnden(x: p.x, y: p.y, dreh: p.dreh, lage: w.lage)
            var k = kanten[w.kante]
            k.vax = (e.0 - k.ax) / dt
            k.vay = (e.1 - k.ay) / dt
            k.vbx = (e.2 - k.bx) / dt
            k.vby = (e.3 - k.by) / dt
            k.ax = e.0
            k.ay = e.1
            k.bx = e.2
            k.by = e.3
            k.rahmen()
            kanten[w.kante] = k
        }
        // 3. Bewegung
        let lebend = kugeln.indices.filter { kugeln[$0].lebt }
        for i in lebend {
            var m = kugeln[i]
            m.vy = m.vy + Rollwerk.schwere * dt
            let s2 = m.vx * m.vx + m.vy * m.vy
            if s2 > Rollwerk.tempoGrenze * Rollwerk.tempoGrenze {
                let f = Rollwerk.tempoGrenze / s2.squareRoot()
                m.vx = m.vx * f
                m.vy = m.vy * f
            }
            m.x = m.x + m.vx * dt
            m.y = m.y + m.vy * dt
            kugeln[i] = m
        }
        // 4. Stöße
        var treffer: [Int: [Treffer: (Double, Double)]] = [:]
        for i in lebend { treffer[i] = [:] }
        for _ in 0..<2 {
            for i in lebend {
                for si in kanten.indices {
                    let k = kanten[si]
                    let m = kugeln[i]
                    if m.x + r < k.minx || m.x - r > k.maxx || m.y + r < k.miny || m.y - r > k.maxy { continue }
                    if let hit = stoss(i, si), k.besitzer >= 0 {
                        let key = Treffer(besitzer: k.besitzer, kante: si)
                        if treffer[i]?[key] == nil { treffer[i]?[key] = hit }
                    }
                }
            }
            paare()
        }
        // 5. Ereignisse
        for i in lebend {
            let rec = treffer[i] ?? [:]
            var jetzt = Set<Int>()
            for key in rec.keys.sorted() {
                guard let hit = rec[key] else { continue }
                let t = hit.0
                let wucht = hit.1
                let owner = key.besitzer
                jetzt.insert(owner)
                let k = kanten[key.kante]
                if let ton = toene[owner], !kugeln[i].beruehrt.contains(owner), wucht > 30.0 {
                    let zuletzt = kugeln[i].kuehl[owner] ?? -1.0
                    if zuletzt < 0.0 || zeit - zuletzt >= 0.2 {
                        klaenge.append(Klang(schritt: schritt, ton: ton, quelle: owner))
                        kugeln[i].kuehl[owner] = zeit
                    }
                }
                if k.rolle == 1 { wippen[owner]?.ziel = t < 0.5 ? 0.0 : 1.0 }
                if k.rolle == 2 { klappen[owner]?.scharf = true }
            }
            kugeln[i].beruehrt = jetzt
            for (bi, g) in glockenListe.enumerated() {
                if kugeln[i].glocken.contains(bi) { continue }
                let dx = kugeln[i].x - g.0
                let dy = kugeln[i].y - g.1
                if dx * dx + dy * dy < Rollwerk.glockenReichweite * Rollwerk.glockenReichweite {
                    kugeln[i].glocken.insert(bi)
                    getroffeneGlocken.insert(bi)
                    klaenge.append(Klang(schritt: schritt, ton: g.2, quelle: 1000 + bi))
                }
            }
        }
        for i in klappen.keys.sorted() {
            guard var f = klappen[i], f.scharf else { continue }
            let k = kanten[f.kante]
            var frei = true
            for j in lebend {
                let m = kugeln[j]
                if Rollwerk.abstand2(m.x, m.y, k.ax, k.ay, k.bx, k.by) < (r + 4.0) * (r + 4.0) {
                    frei = false
                    break
                }
            }
            if frei {
                f.scharf = false
                f.lage = 1 - f.lage
                let e = Teilform.klappenEnden(teile[i], lage: f.lage)
                var neu = k
                neu.ax = e.0
                neu.ay = e.1
                neu.bx = e.2
                neu.by = e.3
                neu.rahmen()
                kanten[f.kante] = neu
            }
            klappen[i] = f
        }
        // 6. Zustand der Murmeln
        for i in lebend {
            var m = kugeln[i]
            defer { kugeln[i] = m }
            if m.x < -30.0 || m.x > Rollwerk.breite + 30.0 || m.y < -30.0 {
                m.lebt = false
                m.lage = .draussen
                continue
            }
            let speed2 = m.vx * m.vx + m.vy * m.vy
            var drin = -1
            for (ci, c) in schalenListe.enumerated() {
                if c.0 - Rollwerk.schalenHalbe < m.x && m.x < c.0 + Rollwerk.schalenHalbe
                    && c.1 < m.y && m.y < c.1 + Rollwerk.schalenTiefe + 4.0 {
                    drin = ci
                    break
                }
            }
            if drin >= 0 && speed2 < Rollwerk.ruheTempo * Rollwerk.ruheTempo {
                m.ruhe = m.ruhe + dt
                if m.ruhe >= Rollwerk.ruheZeit {
                    m.lebt = false
                    m.lage = .daheim
                    m.schale = drin
                    m.vx = 0.0
                    m.vy = 0.0
                }
                continue
            }
            m.ruhe = 0.0
            if speed2 < Rollwerk.klemmTempo * Rollwerk.klemmTempo {
                m.klemm = m.klemm + dt
                if m.klemm >= Rollwerk.klemmZeit {
                    m.lebt = false
                    m.lage = .klemmt
                    m.vx = 0.0
                    m.vy = 0.0
                }
            } else {
                m.klemm = 0.0
            }
        }
        schritt += 1
        zeit = Double(schritt) * dt
        if warteschlange.isEmpty && kugeln.allSatisfy({ !$0.lebt }) { fertig = true }
        if zeit >= Rollwerk.zeitGrenze { fertig = true }
    }

    /// Stoß Murmel gegen Kante; liefert (Kantenparameter, Aufprallwucht) bei Berührung.
    private func stoss(_ i: Int, _ si: Int) -> (Double, Double)? {
        let k = kanten[si]
        var m = kugeln[i]
        let r = Rollwerk.radius
        let abx = k.bx - k.ax
        let aby = k.by - k.ay
        let len2 = abx * abx + aby * aby
        var t = ((m.x - k.ax) * abx + (m.y - k.ay) * aby) / len2
        if t < 0.0 {
            t = 0.0
        } else if t > 1.0 {
            t = 1.0
        }
        let qx = k.ax + abx * t
        let qy = k.ay + aby * t
        let dx = m.x - qx
        let dy = m.y - qy
        let d2 = dx * dx + dy * dy
        if d2 >= r * r || d2 < 1e-12 { return nil }
        let d = d2.squareRoot()
        let nx = dx / d
        let ny = dy / d
        let pen = r - d
        m.x = m.x + nx * pen
        m.y = m.y + ny * pen
        var svx = k.vax + (k.vbx - k.vax) * t
        var svy = k.vay + (k.vby - k.vay) * t
        if k.stoff == .band {
            let ln = len2.squareRoot()
            svx = svx + abx / ln * Teilform.bandTempo
            svy = svy + aby / ln * Teilform.bandTempo
        }
        var rvx = m.vx - svx
        var rvy = m.vy - svy
        let vn = rvx * nx + rvy * ny
        var wucht = 0.0
        if vn < 0.0 {
            wucht = -vn
            let tvx = rvx - nx * vn
            let tvy = rvy - ny * vn
            var raus: Double
            let halt: Double
            switch k.stoff {
            case .feder:
                raus = -vn * 0.9
                if raus < 520.0 { raus = 520.0 }
                halt = 1.0
            case .band:
                raus = 0.0
                halt = 0.85
            default:
                let (e, gleit) = k.stoff.stossUndGleiten
                raus = -vn > 40.0 ? -vn * e : 0.0
                halt = 1.0 - gleit
            }
            rvx = tvx * halt + nx * raus
            rvy = tvy * halt + ny * raus
            m.vx = rvx + svx
            m.vy = rvy + svy
        }
        kugeln[i] = m
        return (t, wucht)
    }

    private func paare() {
        let ms = kugeln.indices.filter { kugeln[$0].lage != .draussen }
        let lim = (2.0 * Rollwerk.radius) * (2.0 * Rollwerk.radius)
        for ii in 0..<ms.count {
            for jj in (ii + 1)..<Swift.max(ii + 1, ms.count) {
                var a = kugeln[ms[ii]]
                var b = kugeln[ms[jj]]
                if !a.lebt && !b.lebt { continue }
                let dx = b.x - a.x
                let dy = b.y - a.y
                let d2 = dx * dx + dy * dy
                if d2 >= lim || d2 < 1e-12 { continue }
                let d = d2.squareRoot()
                let nx = dx / d
                let ny = dy / d
                let pen = 2.0 * Rollwerk.radius - d
                var wa = a.lebt ? 0.5 : 0.0
                var wb = b.lebt ? 0.5 : 0.0
                if !a.lebt { wb = 1.0 }
                if !b.lebt { wa = 1.0 }
                a.x = a.x - nx * pen * wa
                a.y = a.y - ny * pen * wa
                b.x = b.x + nx * pen * wb
                b.y = b.y + ny * pen * wb
                let vn = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny
                if vn < 0.0 {
                    let imp = -1.5 * vn
                    a.vx = a.vx - nx * imp * wa
                    a.vy = a.vy - ny * imp * wa
                    b.vx = b.vx + nx * imp * wb
                    b.vy = b.vy + ny * imp * wb
                }
                kugeln[ms[ii]] = a
                kugeln[ms[jj]] = b
            }
        }
    }

    static func abstand2(_ px: Double, _ py: Double, _ ax: Double, _ ay: Double, _ bx: Double, _ by: Double) -> Double {
        let abx = bx - ax
        let aby = by - ay
        let len2 = abx * abx + aby * aby
        var t = ((px - ax) * abx + (py - ay) * aby) / len2
        if t < 0.0 {
            t = 0.0
        } else if t > 1.0 {
            t = 1.0
        }
        let dx = px - (ax + abx * t)
        let dy = py - (ay + aby * t)
        return dx * dx + dy * dy
    }
}
