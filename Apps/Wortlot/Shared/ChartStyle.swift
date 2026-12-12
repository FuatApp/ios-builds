import SwiftUI

/// Farben der Seekarte: Flachwasser als Grund, Tinte, Korrekturstift-Karmin, Ultramarin für Tiefe.
enum ChartHue {
    static let water = Color("ChartPaper")
    static let ink = Color("SoundingInk")
    static let pencil = Color("PencilRed")
    static let deep = Color("Fathom")
    /// Haarlinien statt Kacheln.
    static var hairline: Color { ink.opacity(0.28) }
    static var faint: Color { ink.opacity(0.62) }
    /// Helle Fläche für die Wörterbuchseite (Papier auf dem Kartentisch).
    static var leaf: Color { Color.white.opacity(0.55) }
}

/// Fraunces (SIL OFL 1.1) über PostScript-Namen; Zahlen in Monospace wie Lotzahlen auf der Karte.
enum Letter {
    static func display(_ size: CGFloat) -> Font { .custom("Fraunces72pt-SemiBold", size: size) }
    static func serif(_ size: CGFloat) -> Font { .custom("Fraunces9pt-Regular", size: size) }
    static func serifItalic(_ size: CGFloat) -> Font { .custom("Fraunces9pt-Italic", size: size) }
    static func serifStrong(_ size: CGFloat) -> Font { .custom("Fraunces9pt-SemiBold", size: size) }
    static func serifHeavy(_ size: CGFloat) -> Font { .custom("Fraunces9pt-Bold", size: size) }
    static func sounding(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
    static func caps(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold, design: .monospaced) }
}

/// Eine waagerechte Haarlinie über die volle Breite.
struct Hairline: View {
    var color: Color = ChartHue.hairline
    var body: some View {
        Rectangle().fill(color).frame(height: 0.75).accessibilityHidden(true)
    }
}

/// Kleine Überschrift in Versalien mit Sperrung, wie eine Legende auf der Karte.
struct LegendCaption: View {
    let text: String
    var tint: Color = ChartHue.faint
    var body: some View {
        Text(text.uppercased())
            .font(Letter.caps(11))
            .tracking(1.6)
            .foregroundStyle(tint)
    }
}
