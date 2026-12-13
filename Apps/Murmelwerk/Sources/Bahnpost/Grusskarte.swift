import CoreImage
import MurmelCore
import UIKit

/// Die Karte zur Bahn: 1080 × 1350, Brett mitten im Lauf, gespielte Töne als Notenzeile und ein
/// QR-Code, der genau diese Bahn öffnet. Gezeichnet mit demselben Zeichenwerk wie das Spiel.
struct Grusskarte {
    static let mass = CGSize(width: 1080, height: 1350)
    /// Kantenlänge des Felds für den QR-Code.
    static let codefeld: CGFloat = 324

    let teile: [Setzling]
    let toene: [Int]
    let adresse: URL?
    private let szene: Brettszene

    init(teile: [Setzling]) {
        self.teile = teile
        adresse = Bahnpost.adresse(teile)
        let werk = Rollwerk(plan: Wiesenbrett.plan, gesetzt: teile).laufen()
        toene = werk.klaenge.map(\.ton)
        szene = Grusskarte.schoensterMoment(teile, klaenge: werk.klaenge)
    }

    /// Kurz nach dem mittleren Ton: Murmeln unterwegs, Glocke schwingt, Noten steigen.
    private static func schoensterMoment(_ teile: [Setzling], klaenge: [Rollwerk.Klang]) -> Brettszene {
        let werk = Rollwerk(plan: Wiesenbrett.plan, gesetzt: teile)
        let ziel = klaenge.isEmpty ? 240 : klaenge[klaenge.count / 2].schritt + 40
        while werk.schritt < ziel && !werk.fertig { werk.schrittVor() }
        return Bandaufnahme.szeneZumZeitpunkt(werk, plan: Wiesenbrett.plan, gesetzt: teile)
    }

    func bild() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let farben = Werkfarben.werkbank
        return UIGraphicsImageRenderer(size: Self.mass, format: format).image { kontext in
            let ctx = kontext.cgContext
            farben.papier.setFill()
            ctx.fill(CGRect(origin: .zero, size: Self.mass))
            schreibe(String(localized: "gruss.titel"), in: CGRect(x: 60, y: 44, width: 960, height: 76),
                     groesse: 58, gewicht: .heavy, farbe: farben.tinte)

            // Brett im Nussrahmen
            let brett = CGRect(x: 60, y: 144, width: 600, height: 1000)
            farben.nuss.setFill()
            UIBezierPath(roundedRect: brett.insetBy(dx: -8, dy: -8), cornerRadius: 26).fill()
            ctx.saveGState()
            UIBezierPath(roundedRect: brett, cornerRadius: 18).addClip()
            Zeichenwerk.zeichne(ctx, rahmen: brett, szene: szene)
            ctx.restoreGState()

            let spalte = CGRect(x: 696, y: 136, width: Self.codefeld, height: 1016)
            zaehler(toene.count, String(localized: "gruss.toene"), oben: spalte.minY, spalte)
            zaehler(teile.count, String(localized: "gruss.teile"), oben: spalte.minY + 200, spalte)
            if let adresse, let code = Self.qrCode(adresse.absoluteString, feld: Int(Self.codefeld)) {
                let feld = CGRect(x: spalte.minX, y: spalte.maxY - Self.codefeld, width: Self.codefeld, height: Self.codefeld)
                schreibe(String(localized: "gruss.scannen"),
                         in: CGRect(x: spalte.minX, y: feld.minY - 112, width: spalte.width, height: 100),
                         groesse: 36, gewicht: .semibold, farbe: farben.tinte)
                UIColor.white.setFill()
                UIBezierPath(roundedRect: feld, cornerRadius: 14).fill()
                let breite = CGFloat(code.width)
                ctx.interpolationQuality = .none
                UIImage(cgImage: code).draw(in: CGRect(x: (feld.midX - breite / 2).rounded(), y: (feld.midY - breite / 2).rounded(),
                                                       width: breite, height: breite))
            }
            notenzeile(ctx, in: CGRect(x: 60, y: 1194, width: 600, height: 110), farben)
            schreibe("Murmelwerk", in: CGRect(x: 696, y: 1218, width: 324, height: 64), groesse: 50, gewicht: .heavy,
                     farbe: farben.nuss)
        }
    }

    private func zaehler(_ zahl: Int, _ wort: String, oben: CGFloat, _ spalte: CGRect) {
        schreibe("\(zahl)", in: CGRect(x: spalte.minX, y: oben, width: spalte.width, height: 128),
                 groesse: 104, gewicht: .heavy, farbe: Werkfarben.werkbank.akzent)
        schreibe(wort, in: CGRect(x: spalte.minX, y: oben + 120, width: spalte.width, height: 48),
                 groesse: 36, gewicht: .semibold, farbe: Werkfarben.werkbank.tinte)
    }

    /// Die Töne des Laufs der Reihe nach, Höhe = Tonstufe, Farbe wie im Spiel; höchstens 24 passen nebeneinander.
    private func notenzeile(_ ctx: CGContext, in feld: CGRect, _ farben: Weltfarben) {
        guard !toene.isEmpty else { return }
        ctx.setStrokeColor(farben.nuss.withAlphaComponent(0.45).cgColor)
        ctx.setLineWidth(2)
        for i in 0..<5 {
            let y = feld.minY + 11 + CGFloat(i) * 22
            ctx.move(to: CGPoint(x: feld.minX, y: y))
            ctx.addLine(to: CGPoint(x: feld.maxX, y: y))
        }
        ctx.strokePath()
        for (i, ton) in toene.prefix(24).enumerated() {
            let x = feld.minX + 24 + CGFloat(i) * 24
            let y = feld.maxY - 11 - CGFloat(ton) * 11
            let hoch = ton < 4
            let hals = hoch ? x + 10 : x - 10
            ctx.setStrokeColor(farben.tinte.cgColor)
            ctx.setLineWidth(2.5)
            ctx.move(to: CGPoint(x: hals, y: y))
            ctx.addLine(to: CGPoint(x: hals, y: hoch ? y - 46 : y + 46))
            ctx.strokePath()
            ctx.setFillColor(Werkfarben.tonFarbe(ton).cgColor)
            ctx.fillEllipse(in: CGRect(x: x - 11, y: y - 9, width: 22, height: 18))
        }
    }

    /// Eine Zeile oder ein kleiner Block; wird verkleinert, bis er ins Feld passt.
    private func schreibe(_ text: String, in feld: CGRect, groesse: CGFloat, gewicht: UIFont.Weight, farbe: UIColor) {
        var punkte = groesse
        while punkte > 16 {
            let grund = UIFont.systemFont(ofSize: punkte, weight: gewicht)
            let schrift = grund.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: punkte) } ?? grund
            let satz = NSAttributedString(string: text, attributes: [.font: schrift, .foregroundColor: farbe])
            let platz = satz.boundingRect(with: CGSize(width: feld.width, height: 4000),
                                          options: [.usesLineFragmentOrigin], context: nil)
            let laengstes = text.split(separator: " ").map { wort in
                (String(wort) as NSString).size(withAttributes: [.font: schrift]).width
            }.max() ?? 0
            if platz.height <= feld.height && laengstes <= feld.width {
                satz.draw(with: feld, options: [.usesLineFragmentOrigin], context: nil)
                return
            }
            punkte -= 2
        }
    }

    /// Gestochen scharf: ganze Pixel je Modul, ringsum vier Module Ruhezone.
    static func qrCode(_ inhalt: String, feld: Int) -> CGImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(inhalt.utf8), forKey: "inputMessage")
        filter.setValue(inhalt.utf8.count <= 200 ? "M" : "L", forKey: "inputCorrectionLevel")
        guard let roh = filter.outputImage else { return nil }
        // Core Image liefert ein Modul Rand; gerechnet wird mit vieren je Seite.
        let module = Int(roh.extent.width) - 2
        let lupe = feld / (module + 8)
        guard lupe >= 3 else { return nil }
        let gross = roh.transformed(by: CGAffineTransform(scaleX: CGFloat(lupe), y: CGFloat(lupe)))
        return CIContext(options: [.useSoftwareRenderer: true]).createCGImage(gross, from: gross.extent)
    }
}
