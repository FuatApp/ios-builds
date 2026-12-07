import SwiftUI
import GebaerdeCore

/// Fingras Farbwelt: warmes Papierweiß, tiefes Petrol, Graphit für Text, Kupfer als Akzent.
/// Nur für diese App entworfen (4.3-Abgrenzung). Kontraste sind im Prüfskript gerechnet.
enum PetrolPaper {
    static let paper = Color(red: 0.969, green: 0.949, blue: 0.914)       // #F7F2E9
    static let paperDeep = Color(red: 0.925, green: 0.894, blue: 0.839)   // #ECE4D6
    static let petrol = Color(red: 0.039, green: 0.290, blue: 0.333)      // #0A4A55
    static let petrolNight = Color(red: 0.020, green: 0.173, blue: 0.200) // #052C33
    static let graphite = Color(red: 0.137, green: 0.153, blue: 0.161)    // #232729
    static let graphiteSoft = Color(red: 0.333, green: 0.353, blue: 0.361) // #555A5C
    static let copper = Color(red: 0.604, green: 0.306, blue: 0.145)      // #9A4E25
    static let hairline = Color(red: 0.039, green: 0.290, blue: 0.333).opacity(0.18)
}

/// Typografie: Überschriften und Buchstaben in der Serifenschrift (New York), Fließtext in der
/// Systemschrift. Alles über Text-Stile, damit Dynamic Type bis zur größten Stufe greift.
enum Letterface {
    static func display(_ style: Font.TextStyle = .largeTitle) -> Font {
        .system(style, design: .serif).weight(.semibold)
    }

    static func glyph(size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .serif)
    }

    static let caps = Font.system(.caption, design: .default).weight(.semibold)
}

// MARK: - Komponenten

/// Gefüllter Knopf: Petrol mit Papierschrift, feine Innenlinie wie ein Stempel.
struct InkPressStyle: ButtonStyle {
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 16)
            .foregroundStyle(prominent ? PetrolPaper.paper : PetrolPaper.petrol)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(prominent ? PetrolPaper.petrol : PetrolPaper.paper)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .inset(by: 3)
                    .stroke(prominent ? PetrolPaper.paper.opacity(0.35) : PetrolPaper.petrol.opacity(0.5), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.82 : 1)
            .contentShape(Rectangle())
    }
}

/// Papierkarte mit Haarlinie.
struct PaperCard: ViewModifier {
    var fill: Color = PetrolPaper.paper

    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(PetrolPaper.hairline, lineWidth: 1))
    }
}

extension View {
    func paperCard(fill: Color = PetrolPaper.paper) -> some View { modifier(PaperCard(fill: fill)) }
}

/// Fortschrittsring: gestrichelte Spur (leer) und durchgezogener Bogen (gefüllt). Die Form
/// trägt die Information, nicht die Farbe allein.
struct TraceRing: View {
    var progress: Double
    var lineWidth: CGFloat = 6
    var color: Color = PetrolPaper.petrol

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.35), style: StrokeStyle(lineWidth: lineWidth / 2, dash: [3, 5]))
            Circle()
                .trim(from: 0, to: max(0, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

/// Buchstaben-Stein im Lernpfad: Glyphe im Kreis, Bogen für die Sicherheit.
struct LetterStone: View {
    let glyph: String
    let strength: Double
    let locked: Bool
    @ScaledMetric(relativeTo: .title2) private var size: CGFloat = 58

    var body: some View {
        ZStack {
            Circle().fill(locked ? PetrolPaper.paperDeep : PetrolPaper.paper)
            TraceRing(progress: locked ? 0 : strength, lineWidth: 4,
                      color: locked ? PetrolPaper.graphiteSoft : PetrolPaper.petrol)
            Text(verbatim: glyph)
                .font(Letterface.glyph(size: size * (glyph.count > 1 ? 0.3 : 0.42)))
                .foregroundStyle(locked ? PetrolPaper.graphiteSoft : PetrolPaper.graphite)
            if locked {
                Image(systemName: "lock.fill")
                    .font(.caption2)
                    .foregroundStyle(PetrolPaper.graphiteSoft)
                    .offset(x: size * 0.33, y: size * 0.33)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Kapselschalter DGS | ASL.
struct AlphabetSwitch: View {
    @Binding var selection: Alphabet

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Alphabet.allCases, id: \.self) { choice in
                Button {
                    selection = choice
                } label: {
                    Text(verbatim: choice.short)
                        .font(.subheadline.weight(.bold))
                        .frame(minWidth: 56, minHeight: 36)
                        .foregroundStyle(selection == choice ? PetrolPaper.paper : PetrolPaper.petrol)
                        .background(Capsule().fill(selection == choice ? PetrolPaper.petrol : Color.clear))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("alphabet.\(choice.rawValue)")
                .accessibilityLabel(Text(choice.longName))
                .accessibilityAddTraits(selection == choice ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().stroke(PetrolPaper.petrol.opacity(0.5), lineWidth: 1))
    }
}
