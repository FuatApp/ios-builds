import SwiftUI
import UIKit
import KrempelCore

/// Warme Trödelmarkt-Palette (Holz, Zeitungspapier, Markise). Textfarben erfüllen WCAG AA auf `paper`
/// und `paperDeep` (ink ≈ 14:1, awning/moss ≈ 4,8:1); Weiß auf `awning`/`moss`/`wood` ≥ 4,5:1.
enum Fleamark {
    static let paper = Color(red: 0xF3 / 255, green: 0xE9 / 255, blue: 0xD2 / 255)
    static let paperDeep = Color(red: 0xE6 / 255, green: 0xD6 / 255, blue: 0xB4 / 255)
    static let ink = Color(red: 0x2B / 255, green: 0x1E / 255, blue: 0x16 / 255)
    static let inkSoft = Color(red: 0x5A / 255, green: 0x45 / 255, blue: 0x36 / 255)
    static let wood = Color(red: 0x6B / 255, green: 0x45 / 255, blue: 0x2A / 255)
    static let woodDark = Color(red: 0x3B / 255, green: 0x2A / 255, blue: 0x1F / 255)
    static let awning = Color(red: 0xB5 / 255, green: 0x44 / 255, blue: 0x2E / 255)
    static let awningCream = Color(red: 0xF7 / 255, green: 0xEF / 255, blue: 0xDF / 255)
    static let moss = Color(red: 0x3F / 255, green: 0x5E / 255, blue: 0x2E / 255)
    static let coin = Color(red: 0xC9 / 255, green: 0x9A / 255, blue: 0x2E / 255)
    static let slate = Color(red: 0x3E / 255, green: 0x4C / 255, blue: 0x5E / 255)

    /// Pixel-Schrift (OFL) für Zahlen und Titel, skaliert mit Dynamic Type. Fehlt die Datei, nimmt
    /// SwiftUI still die Systemschrift.
    static func pixel(_ size: CGFloat, relativeTo style: Font.TextStyle = .title3) -> Font {
        .custom("PixelifySans-Regular", size: size, relativeTo: style)
    }

    /// Fließtext nie unter 15 pt (subheadline) im Spiel.
    static let body: Font = .body
    static let small = Font.subheadline
    static let label = Font.headline

    static func tagColor(_ tag: Tag) -> Color {
        switch tag {
        case .vinyl: return Color(red: 0.20, green: 0.20, blue: 0.24)
        case .porcelain: return Color(red: 0.26, green: 0.38, blue: 0.62)
        case .toys: return Color(red: 0.70, green: 0.27, blue: 0.20)
        case .tools: return Color(red: 0.36, green: 0.36, blue: 0.33)
        case .clocks: return Color(red: 0.50, green: 0.36, blue: 0.12)
        case .art: return Color(red: 0.45, green: 0.22, blue: 0.45)
        case .kitsch: return Color(red: 0.72, green: 0.24, blue: 0.47)
        case .books: return Color(red: 0.24, green: 0.40, blue: 0.24)
        }
    }
}

/// Spielsprache für Katalogtexte.
enum GameLanguage {
    static var current: Lang {
        Locale.current.language.languageCode?.identifier == "de" ? .de : .en
    }
}

/// Zahlen im Format der Region (1.240 / 1,240).
extension Int {
    var grouped: String { formatted(.number.grouping(.automatic)) }
}

/// Prozent als Faktor („×2“, „×1,5“).
func factorText(_ pct: Int) -> String {
    let value = Double(pct) / 100
    return "×" + value.formatted(.number.precision(.fractionLength(0...2)))
}

/// Asset-Namen der Pixelgrafik (liefert der Grafik-Agent). Fehlt ein Asset, zeigt `PixelArt` einen
/// gezeichneten Ersatz statt abzustürzen.
enum ArtName {
    static func dashed(_ id: String) -> String { id.replacingOccurrences(of: ".", with: "-") }
    static func item(_ def: ItemDef) -> [String] {
        ["item-\(def.tag.rawValue)-\(dashed(def.id))", "item-\(dashed(def.id))"]
    }
    static func curio(_ id: String) -> [String] { ["curio-\(dashed(id))"] }
    static func merchant(_ id: String) -> [String] { ["merchant-\(dashed(id))"] }
    static func customer(_ id: String) -> [String] { ["customer-\(dashed(id))"] }
    static func crate(_ id: String) -> [String] { ["crate-\(dashed(id))"] }
    static func weather(_ id: String) -> [String] { ["weather-\(dashed(id))"] }
}

/// Pixelbild mit Nearest-Neighbor-Skalierung. Probiert die Namen der Reihe nach.
struct PixelArt: View {
    let names: [String]
    var size: CGFloat = 48
    var fallbackTint: Color = Fleamark.wood
    var fallbackLetter: String = ""

    init(_ names: [String], size: CGFloat = 48, tint: Color = Fleamark.wood, letter: String = "") {
        self.names = names
        self.size = size
        self.fallbackTint = tint
        self.fallbackLetter = letter
    }

    init(_ name: String, size: CGFloat = 48, tint: Color = Fleamark.wood, letter: String = "") {
        self.init([name], size: size, tint: tint, letter: letter)
    }

    private var image: UIImage? {
        for name in names {
            if let found = UIImage(named: name) { return found }
        }
        return nil
    }

    var body: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            ZStack {
                Rectangle().fill(fallbackTint)
                Rectangle().strokeBorder(Fleamark.woodDark, lineWidth: 2)
                Text(fallbackLetter.prefix(1).uppercased())
                    .font(.system(size: max(size * 0.45, 12), weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color.white)
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
        }
    }
}

/// Holzrahmen-Fläche (Kartenstil des Spiels, harte Kanten statt Glas/Verlauf).
struct PlankPanel: ViewModifier {
    var fill: Color = Fleamark.paper
    func body(content: Content) -> some View {
        content
            .padding(12)
            .background(fill)
            .overlay(Rectangle().strokeBorder(Fleamark.woodDark, lineWidth: 2))
            .background(Rectangle().fill(Fleamark.woodDark).offset(x: 3, y: 3))
    }
}

extension View {
    func plank(_ fill: Color = Fleamark.paper) -> some View { modifier(PlankPanel(fill: fill)) }
}

/// Großer Knopf im Stil eines bemalten Holzschilds.
struct SignButtonStyle: ButtonStyle {
    var fill: Color = Fleamark.awning
    var text: Color = .white

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(text)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 48)
            .frame(maxWidth: .infinity)
            .background(fill.opacity(configuration.isPressed ? 0.8 : 1))
            .overlay(Rectangle().strokeBorder(Fleamark.woodDark, lineWidth: 2))
            .background(Rectangle().fill(Fleamark.woodDark).offset(x: configuration.isPressed ? 1 : 3,
                                                                   y: configuration.isPressed ? 1 : 3))
            .offset(x: configuration.isPressed ? 2 : 0, y: configuration.isPressed ? 2 : 0)
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == SignButtonStyle {
    static var sign: SignButtonStyle { SignButtonStyle() }
    static var signQuiet: SignButtonStyle { SignButtonStyle(fill: Fleamark.paperDeep, text: Fleamark.ink) }
    static var signMoss: SignButtonStyle { SignButtonStyle(fill: Fleamark.moss) }
    static var signWood: SignButtonStyle { SignButtonStyle(fill: Fleamark.wood) }
}

/// Münzbetrag mit Münz-Sprite.
struct CoinLabel: View {
    let amount: Int
    var size: CGFloat = 22

    var body: some View {
        HStack(spacing: 4) {
            PixelArt("ui-coin", size: 18, tint: Fleamark.coin, letter: "T")
            Text(amount.grouped)
                .font(Fleamark.pixel(size, relativeTo: .headline))
                .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(String(format: String(localized: "coins.a11y"), amount.grouped)))
    }
}

/// Markisen-Streifen oben auf Screens.
struct AwningStripe: View {
    var body: some View {
        if UIImage(named: "ui-awning") != nil {
            Image("ui-awning")
                .resizable(resizingMode: .tile)
                .interpolation(.none)
                .frame(height: 24)
                .accessibilityHidden(true)
        } else {
            GeometryReader { geo in
                HStack(spacing: 0) {
                    ForEach(0..<max(Int(geo.size.width / 24) + 1, 1), id: \.self) { i in
                        Rectangle().fill(i.isMultiple(of: 2) ? Fleamark.awning : Fleamark.awningCream)
                            .frame(width: 24)
                    }
                }
            }
            .frame(height: 24)
            .clipped()
            .overlay(alignment: .bottom) { Rectangle().fill(Fleamark.woodDark).frame(height: 2) }
            .accessibilityHidden(true)
        }
    }
}

/// Papier-Hintergrund für alle Screens.
struct PaperBackground: View {
    var body: some View {
        Fleamark.paper.ignoresSafeArea()
    }
}
