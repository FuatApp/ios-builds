import CoreGraphics
import MurmelCore
import UIKit

/// Alles, was auf einem Bild des Bretts zu sehen ist. Wird vom Spielfeld (Canvas), vom Bild-Teilen
/// und vom Video-Export gleich gezeichnet.
struct Brettszene {
    var plan: Bahnplan
    var gesetzt: [Setzling] = []
    /// Kanten des laufenden Rollwerks (Wippe und Weiche bewegen sich); nil = Baumodus.
    var kanten: [Rollwerk.Kante]?
    var kugeln: [(x: Double, y: Double, farbe: Int)] = []
    /// Glockenindex → Sekunden seit dem Anschlag.
    var glut: [Int: Double] = [:]
    /// Aufsteigende Noten: Brettposition, Alter in Sekunden, Tonstufe.
    var noten: [(x: Double, y: Double, alter: Double, ton: Int)] = []
    var vorschau: [(Double, Double)] = []
    var geist: Setzling?
    var geistGueltig = true
    var tipp: Setzling?
    var auswahl: Int?
    var raster = false
    var uhr: Double = 0
}

enum Zeichenwerk {
    static let brettBreite = CGFloat(Rollwerk.breite)
    static let brettHoehe = CGFloat(Rollwerk.hoehe)

    /// Rechteck des Bretts in einer Fläche (Seitenverhältnis 360:600, mittig).
    static func brettRahmen(in flaeche: CGRect) -> CGRect {
        let s = min(flaeche.width / brettBreite, flaeche.height / brettHoehe)
        let w = brettBreite * s
        let h = brettHoehe * s
        return CGRect(x: flaeche.midX - w / 2, y: flaeche.midY - h / 2, width: w, height: h)
    }

    /// Bildschirmpunkt → Brettkoordinate (y nach oben).
    static func brettPunkt(_ p: CGPoint, in rahmen: CGRect) -> (Double, Double) {
        let s = rahmen.width / brettBreite
        return (Double((p.x - rahmen.minX) / s), Double((rahmen.maxY - p.y) / s))
    }

    static func zeichne(_ ctx: CGContext, rahmen: CGRect, szene: Brettszene) {
        let farben = Werkfarben.welt(szene.plan.welt)
        let s = rahmen.width / brettBreite
        ctx.saveGState()
        ctx.translateBy(x: rahmen.minX, y: rahmen.maxY)
        ctx.scaleBy(x: s, y: -s)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        ctx.setFillColor(farben.papier.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: brettBreite, height: brettHoehe))
        if szene.raster { raster(ctx, farben) }
        hintergrund(ctx, farben, welt: szene.plan.welt)

        for w in szene.plan.waende {
            planke(ctx, w.a[0], w.a[1], w.b[0], w.b[1], fuellung: w.stoff == .messing ? farben.messing : farben.nuss,
                   kante: farben.tinte, dicke: 7)
        }
        for s in szene.plan.schalen { schale(ctx, s, farben) }
        startrinne(ctx, szene.plan.start, farben)

        let alle = szene.plan.fest + szene.gesetzt
        for (i, p) in alle.enumerated() {
            let fest = i < szene.plan.fest.count
            teil(ctx, p, index: i, fest: fest, szene: szene, farben: farben, halb: false)
        }
        if let a = szene.auswahl, a < szene.gesetzt.count {
            markiere(ctx, szene.gesetzt[a], farben)
        }
        for (i, g) in szene.plan.glocken.enumerated() {
            glocke(ctx, g, glut: szene.glut[i], farben)
        }
        if szene.vorschau.count > 1 { vorschauLinie(ctx, szene.vorschau, farben) }
        if let tipp = szene.tipp {
            ctx.setAlpha(0.45)
            teil(ctx, tipp, index: -1, fest: false, szene: szene, farben: farben, halb: true)
            ctx.setAlpha(1)
        }
        if let g = szene.geist {
            ctx.setAlpha(0.75)
            teil(ctx, g, index: -1, fest: false, szene: szene, farben: farben, halb: true)
            if !szene.geistGueltig {
                for k in Teilform.umriss(g) {
                    strich(ctx, k.0, k.1, k.2, k.3, farbe: UIColor(red: 0.82, green: 0.16, blue: 0.12, alpha: 0.9), dicke: 9)
                }
            }
            ctx.setAlpha(1)
        }
        for k in szene.kugeln { murmel(ctx, k.x, k.y, farbe: k.farbe, farben) }
        for n in szene.noten { note(ctx, n.x, n.y, alter: n.alter, ton: n.ton) }
        ctx.restoreGState()
    }

    /// Ein einzelnes Teil, eingepasst in ein Rechteck (Vorratsleiste, Bezahlseite).
    static func miniatur(_ ctx: CGContext, rahmen: CGRect, teil: Bauteil, ton: Int?, welt: Int) {
        let farben = Werkfarben.welt(welt)
        let probe = Setzling(teil: teil, x: 0, y: 0, dreh: teil == .rampe || teil == .klangbrett ? 22 : 0, ton: ton)
        let strecken = Teilform.umriss(probe)
        var minx = Double.infinity, maxx = -Double.infinity, miny = Double.infinity, maxy = -Double.infinity
        for k in strecken {
            minx = Swift.min(minx, k.0, k.2)
            maxx = Swift.max(maxx, k.0, k.2)
            miny = Swift.min(miny, k.1, k.3)
            maxy = Swift.max(maxy, k.1, k.3)
        }
        let w = Swift.max(20, maxx - minx + 16)
        let h = Swift.max(20, maxy - miny + 16)
        let s = Swift.min(rahmen.width / CGFloat(w), rahmen.height / CGFloat(h))
        ctx.saveGState()
        ctx.translateBy(x: rahmen.midX, y: rahmen.midY)
        ctx.scaleBy(x: s, y: -s)
        ctx.translateBy(x: CGFloat(-(minx + maxx) / 2), y: CGFloat(-(miny + maxy) / 2))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        let leer = Brettszene(plan: Bahnplan(id: "", welt: welt, nr: 0,
                                             start: .init(x: 0, y: 0, vx: 1, vy: 0, murmeln: [])))
        Zeichenwerk.teil(ctx, probe, index: -1, fest: false, szene: leer, farben: farben, halb: false)
        ctx.restoreGState()
    }

    // MARK: Grund

    private static func raster(_ ctx: CGContext, _ f: Weltfarben) {
        ctx.setFillColor(f.raster.cgColor)
        var y: CGFloat = 20
        while y < brettHoehe {
            var x: CGFloat = 20
            while x < brettBreite {
                ctx.fillEllipse(in: CGRect(x: x - 0.9, y: y - 0.9, width: 1.8, height: 1.8))
                x += 20
            }
            y += 20
        }
    }

    /// Ruhiges Weltmotiv: Werkbank-Maserung, Turmfenster, Zahnräder — sehr blass hinter dem Spiel.
    private static func hintergrund(_ ctx: CGContext, _ f: Weltfarben, welt: Int) {
        ctx.saveGState()
        ctx.setStrokeColor(f.raster.withAlphaComponent(0.55).cgColor)
        ctx.setLineWidth(1.2)
        switch welt {
        case 2:
            for x in stride(from: CGFloat(60), to: brettBreite, by: 120) {
                let bogen = CGMutablePath()
                bogen.move(to: CGPoint(x: x - 26, y: 40))
                bogen.addLine(to: CGPoint(x: x - 26, y: 520))
                bogen.addArc(center: CGPoint(x: x, y: 520), radius: 26, startAngle: .pi, endAngle: 0, clockwise: true)
                bogen.addLine(to: CGPoint(x: x + 26, y: 40))
                ctx.addPath(bogen)
            }
            ctx.strokePath()
        case 3:
            for (cx, cy, r) in [(CGFloat(70), CGFloat(460), CGFloat(46)), (290, 170, 60), (300, 520, 28)] {
                zahnrad(ctx, cx, cy, r)
            }
        default:
            for y in stride(from: CGFloat(30), to: brettHoehe, by: 46) {
                let welle = CGMutablePath()
                welle.move(to: CGPoint(x: 0, y: y))
                welle.addCurve(to: CGPoint(x: brettBreite, y: y + 6), control1: CGPoint(x: 120, y: y + 10),
                               control2: CGPoint(x: 240, y: y - 8))
                ctx.addPath(welle)
            }
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private static func zahnrad(_ ctx: CGContext, _ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) {
        let zaehne = Int(r / 5)
        let pfad = CGMutablePath()
        for i in 0..<(zaehne * 2) {
            let a = CGFloat(i) * .pi / CGFloat(zaehne)
            let rr = i % 2 == 0 ? r : r - 6
            let p = CGPoint(x: cx + cos(a) * rr, y: cy + sin(a) * rr)
            if i == 0 { pfad.move(to: p) } else { pfad.addLine(to: p) }
        }
        pfad.closeSubpath()
        pfad.addEllipse(in: CGRect(x: cx - r * 0.3, y: cy - r * 0.3, width: r * 0.6, height: r * 0.6))
        ctx.addPath(pfad)
        ctx.strokePath()
    }

    // MARK: Bausteine

    private static func strich(_ ctx: CGContext, _ ax: Double, _ ay: Double, _ bx: Double, _ by: Double,
                               farbe: UIColor, dicke: CGFloat) {
        ctx.setStrokeColor(farbe.cgColor)
        ctx.setLineWidth(dicke)
        ctx.move(to: CGPoint(x: ax, y: ay))
        ctx.addLine(to: CGPoint(x: bx, y: by))
        ctx.strokePath()
    }

    /// Holzplanke: dunkle Kante, helle Füllung, feine Maserlinie.
    private static func planke(_ ctx: CGContext, _ ax: Double, _ ay: Double, _ bx: Double, _ by: Double,
                               fuellung: UIColor, kante: UIColor, dicke: CGFloat) {
        strich(ctx, ax, ay, bx, by, farbe: kante, dicke: dicke + 2.2)
        strich(ctx, ax, ay, bx, by, farbe: fuellung, dicke: dicke)
        let mx = (ax + bx) / 2
        let my = (ay + by) / 2
        strich(ctx, ax + (mx - ax) * 0.25, ay + (my - ay) * 0.25, mx + (bx - mx) * 0.6, my + (by - my) * 0.6,
               farbe: kante.withAlphaComponent(0.25), dicke: 0.8)
    }

    private static func punkt(_ ctx: CGContext, _ x: Double, _ y: Double, _ r: CGFloat, _ farbe: UIColor) {
        ctx.setFillColor(farbe.cgColor)
        ctx.fillEllipse(in: CGRect(x: CGFloat(x) - r, y: CGFloat(y) - r, width: r * 2, height: r * 2))
    }

    private static func teil(_ ctx: CGContext, _ p: Setzling, index: Int, fest: Bool, szene: Brettszene,
                             farben f: Weltfarben, halb: Bool) {
        let holz = fest ? f.nuss : f.holz
        let kanten = Teilform.festeKanten(p)
        switch p.teil {
        case .rampe, .bogen, .trichter:
            for k in kanten { planke(ctx, k.0, k.1, k.2, k.3, fuellung: holz, kante: f.tinte, dicke: 6) }
            if p.teil == .rampe, let k = kanten.first {
                punkt(ctx, k.0 + (k.2 - k.0) * 0.12, k.1 + (k.3 - k.1) * 0.12, 1.3, f.tinte)
                punkt(ctx, k.0 + (k.2 - k.0) * 0.88, k.1 + (k.3 - k.1) * 0.88, 1.3, f.tinte)
            }
        case .trampolin:
            if let k = kanten.first {
                // Federn unter dem Tuch
                let (nx, ny) = Drehtafel.drehe(0, -1, p.dreh)
                for t in [0.2, 0.5, 0.8] {
                    let x = k.0 + (k.2 - k.0) * t
                    let y = k.1 + (k.3 - k.1) * t
                    zickzack(ctx, x, y, x + nx * 9, y + ny * 9, f.tinte)
                }
                strich(ctx, k.0 + nx * 9, k.1 + ny * 9, k.2 + nx * 9, k.3 + ny * 9, farbe: f.nuss, dicke: 3)
                strich(ctx, k.0, k.1, k.2, k.3, farbe: f.tinte, dicke: 5)
                strich(ctx, k.0, k.1, k.2, k.3, farbe: Werkfarben.hex(0x3E8A52), dicke: 3.4)
            }
        case .band:
            if let k = kanten.first {
                strich(ctx, k.0, k.1, k.2, k.3, farbe: f.tinte, dicke: 9)
                strich(ctx, k.0, k.1, k.2, k.3, farbe: Werkfarben.hex(0x4A4440), dicke: 7)
                // laufende Rillen
                let laenge = 80.0
                let versatz = (szene.kanten == nil ? 0 : szene.uhr * Teilform.bandTempo).truncatingRemainder(dividingBy: 10)
                var d = versatz
                while d < laenge {
                    let t = d / laenge
                    let x = k.0 + (k.2 - k.0) * t
                    let y = k.1 + (k.3 - k.1) * t
                    punkt(ctx, x, y, 0.9, f.raster)
                    d += 10
                }
                punkt(ctx, k.0, k.1, 3.2, f.messing)
                punkt(ctx, k.2, k.3, 3.2, f.messing)
            }
        case .klangbrett:
            if let k = kanten.first {
                let ton = Werkfarben.tonFarbe(p.ton ?? 0)
                planke(ctx, k.0, k.1, k.2, k.3, fuellung: ton, kante: f.tinte, dicke: 6)
                punkt(ctx, k.0 + (k.2 - k.0) * 0.2, k.1 + (k.3 - k.1) * 0.2, 1.4, f.papier)
                punkt(ctx, k.0 + (k.2 - k.0) * 0.8, k.1 + (k.3 - k.1) * 0.8, 1.4, f.papier)
            }
        case .wippe:
            let e = laufendeKante(szene, besitzer: index, rolle: 1)
                ?? Teilform.wippenEnden(x: p.x, y: p.y, dreh: p.dreh, lage: Double(p.kipp ?? 0))
            let (nx, ny) = Drehtafel.drehe(0, -1, p.dreh)
            let fuss = CGMutablePath()
            fuss.move(to: CGPoint(x: p.x, y: p.y))
            let (lx, ly) = Drehtafel.drehe(-8, -14, p.dreh)
            let (rx, ry) = Drehtafel.drehe(8, -14, p.dreh)
            fuss.addLine(to: CGPoint(x: p.x + lx, y: p.y + ly))
            fuss.addLine(to: CGPoint(x: p.x + rx, y: p.y + ry))
            fuss.closeSubpath()
            ctx.addPath(fuss)
            ctx.setFillColor(f.messing.cgColor)
            ctx.fillPath()
            _ = (nx, ny)
            planke(ctx, e.0, e.1, e.2, e.3, fuellung: holz, kante: f.tinte, dicke: 6)
            punkt(ctx, p.x, p.y, 2, f.tinte)
        case .weiche:
            for k in kanten { planke(ctx, k.0, k.1, k.2, k.3, fuellung: holz, kante: f.tinte, dicke: 5) }
            let e = laufendeKante(szene, besitzer: index, rolle: 2) ?? Teilform.klappenEnden(p, lage: p.kipp ?? 0)
            planke(ctx, e.0, e.1, e.2, e.3, fuellung: f.messing, kante: f.tinte, dicke: 5)
            let (mx, my) = Drehtafel.drehe(0, -9, p.dreh)
            punkt(ctx, p.x + mx, p.y + my, 2.2, f.tinte)
        }
    }

    private static func laufendeKante(_ szene: Brettszene, besitzer: Int, rolle: Int) -> (Double, Double, Double, Double)? {
        guard besitzer >= 0, let kanten = szene.kanten,
              let k = kanten.first(where: { $0.besitzer == besitzer && $0.rolle == rolle }) else { return nil }
        return (k.ax, k.ay, k.bx, k.by)
    }

    private static func zickzack(_ ctx: CGContext, _ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ farbe: UIColor) {
        let pfad = CGMutablePath()
        pfad.move(to: CGPoint(x: ax, y: ay))
        let dx = bx - ax
        let dy = by - ay
        let len = max(0.001, (dx * dx + dy * dy).squareRoot())
        let qx = -dy / len * 2.2
        let qy = dx / len * 2.2
        for i in 1...4 {
            let t = Double(i) / 4.0
            let seite = i % 2 == 0 ? -1.0 : 1.0
            pfad.addLine(to: CGPoint(x: ax + dx * t + (i < 4 ? qx * seite : 0), y: ay + dy * t + (i < 4 ? qy * seite : 0)))
        }
        ctx.addPath(pfad)
        ctx.setStrokeColor(farbe.cgColor)
        ctx.setLineWidth(1)
        ctx.strokePath()
    }

    private static func markiere(_ ctx: CGContext, _ p: Setzling, _ f: Weltfarben) {
        ctx.saveGState()
        ctx.setLineDash(phase: 0, lengths: [3, 3])
        for k in Teilform.umriss(p) {
            strich(ctx, k.0, k.1, k.2, k.3, farbe: f.akzent.withAlphaComponent(0.55), dicke: 14)
        }
        ctx.restoreGState()
        ctx.setLineDash(phase: 0, lengths: [])
    }

    private static func schale(_ ctx: CGContext, _ s: Bahnplan.Schale, _ f: Weltfarben) {
        let h = Rollwerk.schalenHalbe
        let t = Rollwerk.schalenTiefe
        if s.farbe >= 0 {
            ctx.setFillColor(Werkfarben.glasFarbe(s.farbe).withAlphaComponent(0.22).cgColor)
            ctx.fill(CGRect(x: s.x - h, y: s.y, width: h * 2, height: t))
        }
        let pfad = CGMutablePath()
        pfad.move(to: CGPoint(x: s.x - h, y: s.y + t))
        pfad.addLine(to: CGPoint(x: s.x - h, y: s.y))
        pfad.addLine(to: CGPoint(x: s.x + h, y: s.y))
        pfad.addLine(to: CGPoint(x: s.x + h, y: s.y + t))
        ctx.addPath(pfad)
        ctx.setStrokeColor(f.tinte.cgColor)
        ctx.setLineWidth(7.5)
        ctx.strokePath()
        ctx.addPath(pfad)
        ctx.setStrokeColor(f.messing.cgColor)
        ctx.setLineWidth(5)
        ctx.strokePath()
        if s.farbe >= 0 { punkt(ctx, s.x, s.y - 7, 3.5, Werkfarben.glasFarbe(s.farbe)) }
    }

    private static func startrinne(_ ctx: CGContext, _ st: Bahnplan.Startrinne, _ f: Weltfarben) {
        let len = max(1, (st.vx * st.vx + st.vy * st.vy).squareRoot())
        let ux = st.vx / len
        let uy = st.vy / len
        let hinten = (st.x - ux * 26, st.y - uy * 26 + 6)
        strich(ctx, hinten.0, hinten.1, st.x + ux * 4, st.y, farbe: f.tinte, dicke: 21)
        strich(ctx, hinten.0, hinten.1, st.x + ux * 4, st.y, farbe: f.nuss, dicke: 18)
        strich(ctx, hinten.0, hinten.1, st.x + ux * 2, st.y, farbe: f.papier.withAlphaComponent(0.35), dicke: 9)
    }

    private static func glocke(_ ctx: CGContext, _ g: Bahnplan.Glocke, glut: Double?, _ f: Weltfarben) {
        let x = CGFloat(g.x)
        let y = CGFloat(g.y)
        if let glut, glut < 0.8 {
            let r = 12 + CGFloat(glut) * 22
            ctx.setStrokeColor(f.messing.withAlphaComponent(CGFloat(0.8 - glut)).cgColor)
            ctx.setLineWidth(2)
            ctx.strokeEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
        let schwing: CGFloat = glut.map { $0 < 0.6 ? sin(CGFloat($0) * 30) * (0.6 - CGFloat($0)) * 0.5 : 0 } ?? 0
        ctx.saveGState()
        ctx.translateBy(x: x, y: y + 12)
        ctx.rotate(by: schwing)
        ctx.setStrokeColor(f.tinte.cgColor)
        ctx.setLineWidth(1.2)
        ctx.move(to: CGPoint(x: 0, y: 6))
        ctx.addLine(to: CGPoint(x: 0, y: 0))
        ctx.strokePath()
        let koerper = CGMutablePath()
        koerper.move(to: CGPoint(x: -11, y: -21))
        koerper.addQuadCurve(to: CGPoint(x: -7, y: -6), control: CGPoint(x: -8, y: -16))
        koerper.addQuadCurve(to: CGPoint(x: 7, y: -6), control: CGPoint(x: 0, y: 2))
        koerper.addQuadCurve(to: CGPoint(x: 11, y: -21), control: CGPoint(x: 8, y: -16))
        koerper.closeSubpath()
        ctx.addPath(koerper)
        ctx.setFillColor(f.messing.cgColor)
        ctx.fillPath()
        ctx.addPath(koerper)
        ctx.setStrokeColor(f.tinte.cgColor)
        ctx.setLineWidth(1.2)
        ctx.strokePath()
        ctx.setFillColor(f.tinte.cgColor)
        ctx.fillEllipse(in: CGRect(x: -2.4, y: -26, width: 4.8, height: 4.8))
        ctx.restoreGState()
        // Tonstufe als kleine Kerbe in Tonfarbe
        punkt(ctx, g.x, g.y - 19, 2.2, Werkfarben.tonFarbe(g.ton))
    }

    private static func vorschauLinie(_ ctx: CGContext, _ punkte: [(Double, Double)], _ f: Weltfarben) {
        ctx.saveGState()
        ctx.setLineDash(phase: 0, lengths: [4, 5])
        ctx.setStrokeColor(f.akzent.withAlphaComponent(0.75).cgColor)
        ctx.setLineWidth(1.6)
        ctx.move(to: CGPoint(x: punkte[0].0, y: punkte[0].1))
        for p in punkte.dropFirst() { ctx.addLine(to: CGPoint(x: p.0, y: p.1)) }
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func murmel(_ ctx: CGContext, _ x: Double, _ y: Double, farbe: Int, _ f: Weltfarben) {
        let r = CGFloat(Rollwerk.radius)
        let glas = Werkfarben.glasFarbe(farbe)
        let kreis = CGRect(x: CGFloat(x) - r, y: CGFloat(y) - r, width: r * 2, height: r * 2)
        ctx.setFillColor(glas.cgColor)
        ctx.fillEllipse(in: kreis)
        ctx.setStrokeColor(f.tinte.cgColor)
        ctx.setLineWidth(1.3)
        ctx.strokeEllipse(in: kreis)
        // Kern (eingeschlossener Glasfaden) und Lichtpunkt
        ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.45).cgColor)
        ctx.setLineWidth(1.1)
        ctx.move(to: CGPoint(x: x - 3.5, y: y - 2))
        ctx.addQuadCurve(to: CGPoint(x: x + 3.5, y: y + 1.5), control: CGPoint(x: x, y: y + 3))
        ctx.strokePath()
        punkt(ctx, x - 2.6, y + 3, 1.9, UIColor.white.withAlphaComponent(0.85))
    }

    /// Achtelnote, die über der Glocke aufsteigt und verblasst.
    private static func note(_ ctx: CGContext, _ x: Double, _ y: Double, alter: Double, ton: Int) {
        guard alter < 1.2 else { return }
        let a = CGFloat(1.2 - alter) / 1.2
        let nx = CGFloat(x) + CGFloat(sin(alter * 5)) * 4
        let ny = CGFloat(y) + 20 + CGFloat(alter) * 34
        let farbe = Werkfarben.tonFarbe(ton).withAlphaComponent(a)
        ctx.saveGState()
        ctx.translateBy(x: nx, y: ny)
        ctx.rotate(by: 0.35)
        ctx.setFillColor(farbe.cgColor)
        ctx.fillEllipse(in: CGRect(x: -4, y: -2.8, width: 8, height: 5.6))
        ctx.restoreGState()
        ctx.setStrokeColor(farbe.cgColor)
        ctx.setLineWidth(1.4)
        ctx.move(to: CGPoint(x: nx + 3.4, y: ny + 0.5))
        ctx.addLine(to: CGPoint(x: nx + 3.4, y: ny + 15))
        ctx.addQuadCurve(to: CGPoint(x: nx + 8.5, y: ny + 8), control: CGPoint(x: nx + 8, y: ny + 13))
        ctx.strokePath()
    }
}
