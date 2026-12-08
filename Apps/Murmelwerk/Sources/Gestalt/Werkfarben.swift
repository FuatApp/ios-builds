import SwiftUI
import UIKit

/// Feste Farben je Welt (Werkbank, Glockenturm, Uhrwerk). Tinte auf Papier jeweils WCAG-AA.
struct Weltfarben {
    let papier: UIColor
    let holz: UIColor
    let nuss: UIColor
    let messing: UIColor
    let tinte: UIColor
    let akzent: UIColor
    let raster: UIColor

    var papierFarbe: Color { Color(papier) }
    var tintenFarbe: Color { Color(tinte) }
    var akzentFarbe: Color { Color(akzent) }
    var holzFarbe: Color { Color(holz) }
    var nussFarbe: Color { Color(nuss) }
    var messingFarbe: Color { Color(messing) }
}

enum Werkfarben {
    static func hex(_ wert: UInt32) -> UIColor {
        UIColor(red: CGFloat((wert >> 16) & 0xFF) / 255.0,
                green: CGFloat((wert >> 8) & 0xFF) / 255.0,
                blue: CGFloat(wert & 0xFF) / 255.0, alpha: 1)
    }

    static let werkbank = Weltfarben(papier: hex(0xF3EBDD), holz: hex(0xD9A86C), nuss: hex(0x7A4B2A),
                                     messing: hex(0xC99A2E), tinte: hex(0x2B2118), akzent: hex(0xB8653A),
                                     raster: hex(0xD8CCB6))
    static let glockenturm = Weltfarben(papier: hex(0xEEF0F4), holz: hex(0xCFA772), nuss: hex(0x5B4636),
                                        messing: hex(0xC99A2E), tinte: hex(0x1F2533), akzent: hex(0x3C4A63),
                                        raster: hex(0xD3D8E2))
    static let uhrwerk = Weltfarben(papier: hex(0xF1EADF), holz: hex(0xC9935E), nuss: hex(0x6A4129),
                                    messing: hex(0xB8653A), tinte: hex(0x221C17), akzent: hex(0x2F7F7A),
                                    raster: hex(0xDCCFBE))

    static func welt(_ nummer: Int) -> Weltfarben {
        switch nummer {
        case 2: return glockenturm
        case 3: return uhrwerk
        default: return werkbank
        }
    }

    /// Glasfarben der Murmeln (Index = Farbe im Level).
    static let glas: [UIColor] = [hex(0xC8432F), hex(0x2E6AA8), hex(0xD99A1E), hex(0x3E8A52), hex(0x7D4E9A)]

    static func glasFarbe(_ i: Int) -> UIColor { glas[((i % glas.count) + glas.count) % glas.count] }

    /// Farbe eines Klangbretts nach Tonstufe (wie bunte Xylophonplatten, gedämpft).
    static let tonleiste: [UIColor] = [hex(0xC8432F), hex(0xD9792B), hex(0xD9A81E), hex(0x6E9A3C),
                                       hex(0x2F7F7A), hex(0x2E6AA8), hex(0x6A4F9A), hex(0xA8456E)]

    static func tonFarbe(_ ton: Int) -> UIColor { tonleiste[((ton % 8) + 8) % 8] }
}

extension Font {
    /// SF Rounded in fester Stufe, folgt Dynamic Type.
    static func werk(_ stil: Font.TextStyle, _ gewicht: Font.Weight = .regular) -> Font {
        .system(stil, design: .rounded).weight(gewicht)
    }
}
