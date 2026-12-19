import SwiftUI

/// Instrumententafel-Farben (App + Widgets). Eigene Linie, nichts aus anderen Apps des Kontos.
enum Palette {
    /// Tiefes Anthrazit (Icon-Hintergrund #15171B).
    static let panel = Color(red: 0x15 / 255, green: 0x17 / 255, blue: 0x1B / 255)
    /// Etwas hellere Fläche für abgesetzte Bereiche (#1E2127).
    static let panelRaised = Color(red: 0x1E / 255, green: 0x21 / 255, blue: 0x27 / 255)
    /// Warmes Bernstein wie Zeigerbeleuchtung (#F2A33A) — einziger Akzent.
    static let amber = Color(red: 0xF2 / 255, green: 0xA3 / 255, blue: 0x3A / 255)
    /// Gedämpftes Bernstein für feine Skalenstriche (#C98529).
    static let amberDim = Color(red: 0xC9 / 255, green: 0x85 / 255, blue: 0x29 / 255)
    /// Grau der ausgeschalteten Skala (#5A5F69).
    static let scaleOff = Color(red: 0x5A / 255, green: 0x5F / 255, blue: 0x69 / 255)
    /// Text hell (#ECE8E1, leicht warm statt reinweiß).
    static let ink = Color(red: 0xEC / 255, green: 0xE8 / 255, blue: 0xE1 / 255)
    /// Sekundärtext (#9AA0AA).
    static let inkDim = Color(red: 0x9A / 255, green: 0xA0 / 255, blue: 0xAA / 255)
}
