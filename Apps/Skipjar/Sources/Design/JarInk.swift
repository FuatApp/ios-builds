import SwiftUI

/// Farben und Schriften von Skipjar. Farbwerte stehen in den Colorsets (Assets.xcassets), Abgleich mit den
/// anderen Apps in docs/skipjar/AEHNLICHKEIT-FARBEN.md.
enum JarInk {
    static let aubergine = Color("Aubergine")
    static let plum = Color("Plum")
    static let mint = Color("Mint")
    static let sugar = Color("Sugar")
    static let coral = Color("Coral")

    /// Überschriften und große Zahlen: Serifenschrift des Systems (New York).
    static func display(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    /// Zahlen in Tabellen und Codes: gleich breite Ziffern.
    static func figures(_ size: CGFloat) -> Font {
        .system(size: size, weight: .medium, design: .monospaced)
    }
}

/// Flache Knöpfe mit leichtem Eindruck beim Drücken.
struct JarButtonStyle: ButtonStyle {
    enum Tone { case mint, coral, quiet }
    let tone: Tone

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(foreground)
            .background(background.opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(JarInk.sugar.opacity(tone == .quiet ? 0.25 : 0), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }

    private var foreground: Color {
        switch tone {
        case .mint: return JarInk.aubergine
        case .coral: return JarInk.aubergine
        case .quiet: return JarInk.sugar
        }
    }

    private var background: Color {
        switch tone {
        case .mint: return JarInk.mint
        case .coral: return JarInk.coral
        case .quiet: return JarInk.plum
        }
    }
}

/// Karte mit Pflaumen-Fläche, Grundbaustein der Screens.
struct Slab<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(JarInk.plum, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
