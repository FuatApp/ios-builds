import SwiftUI
import UIKit
import WidgetKit

// Die Zifferblätter. Dieselben Ansichten zeichnen das echte Widget, das Studio und das Cockpit:
// Was die Vorschau zeigt, ist dieselbe Ansicht wie im Widget.
// Nur `Shape`/`Text`, kein Canvas und keine Bitmaps. Einzige Weichzeichnung: das Leuchten der Nixie-Röhre.
// Alle Maße hängen an der Kachelseite (u = Seite / 158), Schriftgrößen folgen also der Fläche,
// nicht der dynamischen Schrift: Das Widget muss im Auto auf einen Blick lesbar bleiben.

struct FaceMetrics {
    let width: CGFloat
    let height: CGFloat
    let u: CGFloat
    var side: CGFloat { min(width, height) }
}

// MARK: - Einstieg

struct FaceView: View {
    let face: WidgetFace
    let accent: Color
    let content: FaceContent
    /// 0…1: Zeiger-Einlauf beim Öffnen (nur App). Widgets zeichnen immer 1.
    var sweep: Double = 1

    var body: some View {
        GeometryReader { geo in
            let u = min(geo.size.width, geo.size.height) / 158
            let footer: CGFloat = content.footnote == nil ? 0 : 15 * u
            let m = FaceMetrics(width: geo.size.width, height: geo.size.height - footer, u: u)
            VStack(spacing: 0) {
                faceBody(m)
                    .frame(width: m.width, height: m.height)
                if let footnote = content.footnote {
                    Text(verbatim: footnote)
                        .font(.system(size: 10 * u, weight: .medium))
                        .foregroundStyle(Palette.inkDim)
                        .frame(height: footer, alignment: .top)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: content.spoken))
    }

    @ViewBuilder
    private func faceBody(_ m: FaceMetrics) -> some View {
        if content.isPlaceholder {
            PlaceholderFace(content: content, accent: accent, m: m)
        } else {
            switch face {
            case .gauge:
                if content.hands != nil {
                    GaugeClockFace(content: content, accent: accent, sweep: sweep, m: m)
                } else {
                    GaugeFace(content: content, accent: accent, sweep: sweep, m: m)
                }
            case .mono: MonoFace(content: content, accent: accent, m: m)
            case .flip: FlipFace(content: content, accent: accent, m: m)
            case .nixie: NixieFace(content: content, accent: accent, m: m)
            case .lcd: LCDFace(content: content, accent: accent, m: m)
            case .splitFlap: SplitFlapFace(content: content, accent: accent, m: m)
            case .photoOverlay: PhotoOverlayFace(content: content, accent: accent, m: m)
            }
        }
    }
}

/// Hintergrund eines Widgets: Ton, optional Foto, Abdunkelung.
struct FaceBackdrop: View {
    let design: WidgetDesign
    var photo: UIImage?
    var hasTextOnPhoto: Bool = true

    var body: some View {
        ZStack {
            design.tone.color
            if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .widgetAccentedRenderingMode(.fullColor)
                    .scaledToFill()
                Color.black.opacity(design.effectiveDim(hasTextOnPhoto: hasTextOnPhoto))
            }
        }
    }
}

// MARK: - Gemeinsame Teile

private struct FaceHeader: View {
    let content: FaceContent
    let accent: Color
    let m: FaceMetrics

    var body: some View {
        HStack(spacing: 4 * m.u) {
            Image(systemName: content.symbol)
                .font(.system(size: 11 * m.u, weight: .semibold))
                .foregroundStyle(accent)
                .widgetAccentable()
            Text(verbatim: content.caption.uppercased())
                .font(.system(size: 11 * m.u, weight: .semibold))
                .tracking(0.8 * m.u)
                .foregroundStyle(Palette.inkDim)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if content.live {
                Circle().fill(accent).frame(width: 6 * m.u, height: 6 * m.u)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Zeile unter der Hauptanzeige: Einheit in Akzentfarbe, Detail gedämpft.
private struct FaceDetailLine: View {
    let content: FaceContent
    let accent: Color
    let m: FaceMetrics

    var body: some View {
        HStack(spacing: 5 * m.u) {
            if let unit = content.unit {
                Text(verbatim: unit)
                    .font(.system(size: 14 * m.u, weight: .semibold))
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .fixedSize()
            }
            if let detail = content.detail {
                Text(verbatim: detail)
                    .font(.system(size: 14 * m.u, weight: .medium))
                    .foregroundStyle(content.detailIsAlert ? accent : Palette.inkDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Teilt einen Wert in Zellen auf; Trennzeichen (Doppelpunkt) bekommen eine schmale Zelle.
enum FaceCells {
    static func isSeparator(_ c: Character) -> Bool { c == ":" || c == "." }

    static func width(for chars: [Character], available: CGFloat, separator: CGFloat, gap: CGFloat, maximum: CGFloat) -> CGFloat {
        let seps = chars.filter(isSeparator).count
        let cards = max(1, chars.count - seps)
        let room = available - CGFloat(seps) * separator - CGFloat(max(0, chars.count - 1)) * gap
        return min(maximum, room / CGFloat(cards))
    }

    /// Zellen mit stabiler Kennung für `ForEach`.
    static func indexed(_ chars: [Character]) -> [IndexedCharacter] {
        chars.enumerated().map { IndexedCharacter(id: $0.offset, character: $0.element) }
    }

    /// Text auf die Zellenzahl bringen: zu lang wird abgeschnitten, zu kurz mit leeren Blättern ergänzt.
    static func fitted(_ text: String, cells: Int) -> [Character] {
        let chars = Array(text.uppercased().prefix(cells))
        return chars + Array(repeating: Character(" "), count: max(0, cells - chars.count))
    }
}

struct IndexedCharacter: Identifiable {
    let id: Int
    let character: Character
}

// MARK: - Formen

/// Skalenstriche auf einem Kreisbogen, sichtbar bis `to` (animierbar: Einlauf beim Öffnen).
struct DialTicks: Shape {
    var ticks: Int = 54
    var majorEvery: Int = 6
    var major: Bool
    var startAngle: Double = 135
    var sweepAngle: Double = 270
    var to: Double = 1
    var lengthRatio: CGFloat = 0.11

    var animatableData: Double {
        get { to }
        set { to = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard ticks > 0, to > 0 else { return p }
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        for i in 0...ticks where (i % majorEvery == 0) == major {
            let t = Double(i) / Double(ticks)
            if t > to + 0.0001 { break }
            let a = (startAngle + sweepAngle * t) * Double.pi / 180
            let inner = r * (1 - (major ? lengthRatio : lengthRatio * 0.5))
            p.move(to: CGPoint(x: c.x + CGFloat(cos(a)) * inner, y: c.y + CGFloat(sin(a)) * inner))
            p.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r))
        }
        return p
    }
}

/// Zeiger/Uhrzeiger: spitz zulaufender Balken vom Mittelpunkt aus in Richtung `angle`.
struct RadialBar: Shape {
    var angle: Double
    /// Beginn und Ende als Anteil des Radius (negativ = Schwanz hinter der Achse).
    var inner: CGFloat
    var outer: CGFloat
    var widthRatio: CGFloat

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        let a = angle * Double.pi / 180
        let dir = CGPoint(x: CGFloat(cos(a)), y: CGFloat(sin(a)))
        let normal = CGPoint(x: -dir.y, y: dir.x)
        let w = r * widthRatio / 2
        func point(_ along: CGFloat, _ across: CGFloat) -> CGPoint {
            CGPoint(x: c.x + dir.x * along * r + normal.x * across,
                    y: c.y + dir.y * along * r + normal.y * across)
        }
        var p = Path()
        p.move(to: point(inner, -w))
        p.addLine(to: point(outer, -w * 0.35))
        p.addLine(to: point(outer, w * 0.35))
        p.addLine(to: point(inner, w))
        p.closeSubpath()
        return p
    }
}

// MARK: - Rundinstrument

/// Wert in der Mitte, Zeiger nur außen auf der Skala: Die Zahl bleibt immer frei lesbar.
private struct GaugeFace: View {
    let content: FaceContent
    let accent: Color
    let sweep: Double
    let m: FaceMetrics

    var body: some View {
        let shown = (content.fraction ?? 0) * sweep
        ZStack {
            DialTicks(major: true).stroke(Palette.scaleOff, lineWidth: 1.8 * m.u)
            DialTicks(major: false).stroke(Palette.scaleOff, lineWidth: 1 * m.u)
            DialTicks(major: true, to: shown).stroke(accent, lineWidth: 1.8 * m.u).widgetAccentable()
            DialTicks(major: false, to: shown).stroke(accent, lineWidth: 1 * m.u).widgetAccentable()
            RadialBar(angle: 135 + 270 * shown, inner: 0.62, outer: 1.0, widthRatio: 0.05)
                .fill(Palette.ink)
            VStack(spacing: 0) {
                Text(verbatim: content.value)
                    .font(.system(size: 40 * m.u, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                    .widgetAccentable()
                if let unit = content.unit {
                    Text(verbatim: unit)
                        .font(.system(size: 13 * m.u, weight: .semibold))
                        .foregroundStyle(accent)
                        .lineLimit(1)
                }
                if let detail = content.detail {
                    Text(verbatim: detail)
                        .font(.system(size: 11 * m.u, weight: .medium))
                        .foregroundStyle(content.detailIsAlert ? accent : Palette.inkDim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(width: m.side * 0.66)
            Image(systemName: content.symbol)
                .font(.system(size: 13 * m.u, weight: .semibold))
                .foregroundStyle(accent)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 2 * m.u)
                .widgetAccentable()
        }
        .padding(7 * m.u)
        .frame(width: m.side, height: m.side)
        .frame(width: m.width, height: m.height)
    }
}

/// Uhr als Rundinstrument: volle Skala, Zeiger, nur die vier Hauptziffern.
private struct GaugeClockFace: View {
    let content: FaceContent
    let accent: Color
    let sweep: Double
    let m: FaceMetrics

    private static let numerals = [12, 3, 6, 9]

    var body: some View {
        let hands = content.hands ?? ClockHands(hour: 0, minute: 0)
        let side = m.side - 14 * m.u
        ZStack {
            DialTicks(ticks: 60, majorEvery: 5, major: true, startAngle: -90, sweepAngle: 360)
                .stroke(accent, lineWidth: 2 * m.u)
                .widgetAccentable()
            DialTicks(ticks: 60, majorEvery: 5, major: false, startAngle: -90, sweepAngle: 360)
                .stroke(Palette.scaleOff, lineWidth: 1 * m.u)
            ForEach(Self.numerals, id: \.self) { hour in
                Text(verbatim: String(hour))
                    .font(.system(size: 17 * m.u, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .position(numeralPosition(hour, side: side))
            }
            if let date = content.shortDetail {
                Text(verbatim: date)
                    .font(.system(size: 10 * m.u, weight: .semibold))
                    .foregroundStyle(Palette.inkDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: side * 0.4)
                    .position(x: side / 2, y: side * 0.66)
            }
            RadialBar(angle: -90 + (hands.hourAngle + 90) * sweep, inner: -0.08, outer: 0.5, widthRatio: 0.075)
                .fill(Palette.ink)
                .widgetAccentable()
            RadialBar(angle: -90 + (hands.minuteAngle + 90) * sweep, inner: -0.12, outer: 0.84, widthRatio: 0.05)
                .fill(accent)
                .widgetAccentable()
            Circle().fill(accent).frame(width: 9 * m.u, height: 9 * m.u)
            Circle().fill(Palette.panel).frame(width: 3 * m.u, height: 3 * m.u)
        }
        .frame(width: side, height: side)
        .frame(width: m.width, height: m.height)
    }

    private func numeralPosition(_ hour: Int, side: CGFloat) -> CGPoint {
        let a = (Double(hour % 12) * 30 - 90) * Double.pi / 180
        return CGPoint(x: side / 2 + CGFloat(cos(a)) * side * 0.345,
                       y: side / 2 + CGFloat(sin(a)) * side * 0.345)
    }
}

// MARK: - Mono

private struct MonoFace: View {
    let content: FaceContent
    let accent: Color
    let m: FaceMetrics

    var body: some View {
        VStack(alignment: .leading, spacing: 5 * m.u) {
            FaceHeader(content: content, accent: accent, m: m)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 4 * m.u) {
                Text(verbatim: content.value)
                    .font(.system(size: 52 * m.u, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                    .widgetAccentable()
                if let unit = content.unit {
                    Text(verbatim: unit)
                        .font(.system(size: 15 * m.u, weight: .semibold))
                        .foregroundStyle(accent)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            Rectangle().fill(accent).frame(width: 30 * m.u, height: 2 * m.u).widgetAccentable()
            if let detail = content.detail {
                Text(verbatim: detail)
                    .font(.system(size: 15 * m.u, weight: .medium))
                    .foregroundStyle(content.detailIsAlert ? accent : Palette.inkDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(13 * m.u)
        .frame(width: m.width, height: m.height, alignment: .topLeading)
    }
}

// MARK: - Klappziffern

private struct FlipCard: View {
    let character: Character
    let width: CGFloat
    let height: CGFloat
    let accent: Color
    let u: CGFloat

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                Color(white: 0.17)
                Color(white: 0.12)
            }
            .clipShape(RoundedRectangle(cornerRadius: 4 * u, style: .continuous))
            Text(verbatim: String(character))
                .font(.system(size: min(height * 0.82, width * 1.3), weight: .bold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .widgetAccentable()
            // Klappkante mit zwei Scharnieren.
            Rectangle().fill(Color.black).frame(height: max(1, 1.2 * u))
            HStack {
                Rectangle().fill(accent).frame(width: 2 * u, height: 7 * u)
                Spacer(minLength: 0)
                Rectangle().fill(accent).frame(width: 2 * u, height: 7 * u)
            }
        }
        .frame(width: width, height: height)
    }
}

private struct ColonDots: View {
    let color: Color
    let dot: CGFloat
    let spacing: CGFloat

    var body: some View {
        VStack(spacing: spacing) {
            Circle().fill(color).frame(width: dot, height: dot)
            Circle().fill(color).frame(width: dot, height: dot)
        }
    }
}

private struct FlipFace: View {
    let content: FaceContent
    let accent: Color
    let m: FaceMetrics

    var body: some View {
        let chars = Array(content.value.uppercased())
        let cardW = FaceCells.width(for: chars, available: m.width - 20 * m.u, separator: 8 * m.u,
                                    gap: 3 * m.u, maximum: 46 * m.u)
        let cardH = min(76 * m.u, cardW * 1.75)
        VStack(alignment: .leading, spacing: 6 * m.u) {
            FaceHeader(content: content, accent: accent, m: m)
            Spacer(minLength: 0)
            HStack(spacing: 3 * m.u) {
                ForEach(FaceCells.indexed(chars)) { item in
                    if FaceCells.isSeparator(item.character) {
                        ColonDots(color: accent, dot: 5 * m.u, spacing: 10 * m.u)
                            .frame(width: 8 * m.u)
                    } else {
                        FlipCard(character: item.character, width: cardW, height: cardH, accent: accent, u: m.u)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            FaceDetailLine(content: content, accent: accent, m: m)
        }
        .padding(.horizontal, 10 * m.u)
        .padding(.vertical, 11 * m.u)
        .frame(width: m.width, height: m.height, alignment: .topLeading)
    }
}

// MARK: - Nixie-Röhre (das einzige echte Leuchten: Gas glimmt nun einmal)

private struct NixieTube: View {
    let character: Character
    let width: CGFloat
    let height: CGFloat
    let accent: Color
    let u: CGFloat

    var body: some View {
        let size = min(height * 0.72, width * 1.45)
        ZStack {
            Capsule().fill(Color.white.opacity(0.03))
            Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: max(0.5, 0.8 * u))
            // Die übrigen Kathoden im Glas schimmern dunkel durch.
            Text(verbatim: "8")
                .font(.system(size: size, weight: .light, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.07))
            Text(verbatim: String(character))
                .font(.system(size: size, weight: .regular, design: .rounded))
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .shadow(color: accent.opacity(0.9), radius: 2.5 * u)
                .shadow(color: accent.opacity(0.55), radius: 9 * u)
                .widgetAccentable()
        }
        .frame(width: width, height: height)
    }
}

private struct NixieFace: View {
    let content: FaceContent
    let accent: Color
    let m: FaceMetrics

    var body: some View {
        let chars = Array(content.value.uppercased())
        let tubeW = FaceCells.width(for: chars, available: m.width - 18 * m.u, separator: 8 * m.u,
                                    gap: 2 * m.u, maximum: 46 * m.u)
        let tubeH = min(84 * m.u, tubeW * 2.1)
        VStack(alignment: .leading, spacing: 6 * m.u) {
            FaceHeader(content: content, accent: accent, m: m)
            Spacer(minLength: 0)
            HStack(spacing: 2 * m.u) {
                ForEach(FaceCells.indexed(chars)) { item in
                    if FaceCells.isSeparator(item.character) {
                        ColonDots(color: accent, dot: 4 * m.u, spacing: 10 * m.u)
                            .shadow(color: accent.opacity(0.8), radius: 4 * m.u)
                            .frame(width: 8 * m.u)
                    } else {
                        NixieTube(character: item.character, width: tubeW, height: tubeH, accent: accent, u: m.u)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            FaceDetailLine(content: content, accent: accent, m: m)
        }
        .padding(.horizontal, 9 * m.u)
        .padding(.vertical, 11 * m.u)
        .frame(width: m.width, height: m.height, alignment: .topLeading)
    }
}

// MARK: - LCD-Segmente

/// Sieben-Segment-Zuordnung (rein, testbar). Fehlt ein Zeichen, zeichnet die Anzeige Text.
enum SevenSegment {
    enum Seg: CaseIterable {
        case a, b, c, d, e, f, g
    }

    static func segments(for character: Character) -> Set<Seg>? {
        switch String(character).lowercased() {
        case "0", "o": return [.a, .b, .c, .d, .e, .f]
        case "1", "i": return [.b, .c]
        case "2", "z": return [.a, .b, .g, .e, .d]
        case "3": return [.a, .b, .g, .c, .d]
        case "4": return [.f, .g, .b, .c]
        case "5", "s": return [.a, .f, .g, .c, .d]
        case "6": return [.a, .f, .g, .e, .c, .d]
        case "7": return [.a, .b, .c]
        case "8": return Set(Seg.allCases)
        case "9": return [.a, .b, .c, .d, .f, .g]
        case "-": return [.g]
        case " ": return []
        case "°": return [.a, .b, .f, .g]
        case "a": return [.a, .b, .c, .e, .f, .g]
        case "b": return [.f, .e, .g, .c, .d]
        case "c": return [.a, .f, .e, .d]
        case "d": return [.b, .c, .d, .e, .g]
        case "e": return [.a, .f, .g, .e, .d]
        case "f": return [.a, .f, .g, .e]
        case "g": return [.a, .f, .e, .d, .c]
        case "h": return [.f, .e, .g, .b, .c]
        case "j": return [.b, .c, .d]
        case "l": return [.f, .e, .d]
        case "n": return [.e, .g, .c]
        case "p": return [.a, .b, .f, .g, .e]
        case "r": return [.e, .g]
        case "t": return [.f, .g, .e, .d]
        case "u": return [.f, .e, .d, .c, .b]
        case "y": return [.f, .g, .b, .c, .d]
        default: return nil
        }
    }
}

/// Zeichnet die gewählten Segmente als sechseckige Balken.
struct SegmentShape: Shape {
    var lit: Set<SevenSegment.Seg>

    func path(in rect: CGRect) -> Path {
        let t = rect.width * 0.17
        let gap = t * 0.14
        let x0 = rect.minX + t / 2
        let x1 = rect.maxX - t / 2
        let y0 = rect.minY + t / 2
        let ym = rect.midY
        let y1 = rect.maxY - t / 2

        func horizontal(_ y: CGFloat) -> Path {
            var p = Path()
            let a = x0 + gap
            let b = x1 - gap
            p.move(to: CGPoint(x: a, y: y))
            p.addLine(to: CGPoint(x: a + t / 2, y: y - t / 2))
            p.addLine(to: CGPoint(x: b - t / 2, y: y - t / 2))
            p.addLine(to: CGPoint(x: b, y: y))
            p.addLine(to: CGPoint(x: b - t / 2, y: y + t / 2))
            p.addLine(to: CGPoint(x: a + t / 2, y: y + t / 2))
            p.closeSubpath()
            return p
        }

        func vertical(_ x: CGFloat, _ top: CGFloat, _ bottom: CGFloat) -> Path {
            var p = Path()
            let a = top + gap
            let b = bottom - gap
            p.move(to: CGPoint(x: x, y: a))
            p.addLine(to: CGPoint(x: x + t / 2, y: a + t / 2))
            p.addLine(to: CGPoint(x: x + t / 2, y: b - t / 2))
            p.addLine(to: CGPoint(x: x, y: b))
            p.addLine(to: CGPoint(x: x - t / 2, y: b - t / 2))
            p.addLine(to: CGPoint(x: x - t / 2, y: a + t / 2))
            p.closeSubpath()
            return p
        }

        var path = Path()
        for seg in SevenSegment.Seg.allCases where lit.contains(seg) {
            switch seg {
            case .a: path.addPath(horizontal(y0))
            case .g: path.addPath(horizontal(ym))
            case .d: path.addPath(horizontal(y1))
            case .f: path.addPath(vertical(x0, y0, ym))
            case .b: path.addPath(vertical(x1, y0, ym))
            case .e: path.addPath(vertical(x0, ym, y1))
            case .c: path.addPath(vertical(x1, ym, y1))
            }
        }
        return path
    }
}

private struct LCDFace: View {
    let content: FaceContent
    let accent: Color
    let m: FaceMetrics

    var body: some View {
        let chars = Array(content.value)
        let plate = m.width - 16 * m.u
        let cellW = FaceCells.width(for: chars, available: plate - 12 * m.u, separator: 7 * m.u,
                                    gap: 3 * m.u, maximum: 40 * m.u)
        let cellH = min(72 * m.u, cellW * 1.8)
        VStack(alignment: .leading, spacing: 7 * m.u) {
            FaceHeader(content: content, accent: accent, m: m)
            Spacer(minLength: 0)
            HStack(spacing: 3 * m.u) {
                ForEach(FaceCells.indexed(chars)) { item in
                    glyph(item.character, width: cellW, height: cellH)
                }
            }
            .padding(.vertical, 8 * m.u)
            .frame(width: plate)
            .background(RoundedRectangle(cornerRadius: 5 * m.u, style: .continuous)
                .fill(Color(red: 0.035, green: 0.05, blue: 0.04)))
            .overlay(RoundedRectangle(cornerRadius: 5 * m.u, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: max(0.5, 0.8 * m.u)))
            Spacer(minLength: 0)
            FaceDetailLine(content: content, accent: accent, m: m)
        }
        .padding(.horizontal, 8 * m.u)
        .padding(.vertical, 11 * m.u)
        .frame(width: m.width, height: m.height, alignment: .topLeading)
    }

    @ViewBuilder
    private func glyph(_ c: Character, width: CGFloat, height: CGFloat) -> some View {
        if FaceCells.isSeparator(c) {
            VStack(spacing: 12 * m.u) {
                Rectangle().fill(accent).frame(width: 5 * m.u, height: 5 * m.u)
                Rectangle().fill(accent).frame(width: 5 * m.u, height: 5 * m.u)
            }
            .frame(width: 7 * m.u)
            .widgetAccentable()
        } else if let lit = SevenSegment.segments(for: c) {
            ZStack {
                SegmentShape(lit: Set(SevenSegment.Seg.allCases)).fill(Color.white.opacity(0.06))
                SegmentShape(lit: lit).fill(accent).widgetAccentable()
            }
            .frame(width: width, height: height)
        } else {
            Text(verbatim: String(c))
                .font(.system(size: height * 0.8, weight: .semibold, design: .monospaced))
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(width: width, height: height)
                .widgetAccentable()
        }
    }
}

// MARK: - Fallblatt

private struct FlapCell: View {
    let character: Character
    let width: CGFloat
    let height: CGFloat
    let size: CGFloat
    let color: Color
    let u: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2 * u, style: .continuous).fill(Color(white: 0.11))
            Text(verbatim: String(character))
                .font(.system(size: size, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Rectangle().fill(Color.black).frame(height: max(0.5, 0.8 * u))
        }
        .frame(width: width, height: height)
    }
}

private struct FlapRow: View {
    let text: String
    let cells: Int
    let width: CGFloat
    let height: CGFloat
    let size: CGFloat
    let color: Color
    let u: CGFloat

    var body: some View {
        HStack(spacing: 2 * u) {
            ForEach(FaceCells.indexed(FaceCells.fitted(text, cells: cells))) { item in
                FlapCell(character: item.character, width: width, height: height, size: size, color: color, u: u)
            }
        }
    }
}

private struct SplitFlapFace: View {
    let content: FaceContent
    let accent: Color
    let m: FaceMetrics

    var body: some View {
        let room = m.width - 16 * m.u
        let small = 9
        let smallW = (room - CGFloat(small - 1) * 2 * m.u) / CGFloat(small)
        let bigCount = max(1, min(6, content.value.count))
        let bigW = min(30 * m.u, (room - CGFloat(bigCount - 1) * 2 * m.u) / CGFloat(bigCount))
        VStack(spacing: 7 * m.u) {
            FlapRow(text: content.shortCaption ?? content.caption, cells: small,
                    width: smallW, height: 21 * m.u, size: 14 * m.u, color: Palette.inkDim, u: m.u)
            Spacer(minLength: 0)
            FlapRow(text: content.value, cells: bigCount,
                    width: bigW, height: bigW * 1.5, size: bigW * 1.1, color: Palette.ink, u: m.u)
                .widgetAccentable()
            if let unit = content.unit {
                Text(verbatim: unit.uppercased())
                    .font(.system(size: 12 * m.u, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            FlapRow(text: content.shortDetail ?? content.detail ?? "", cells: small,
                    width: smallW, height: 21 * m.u, size: 14 * m.u, color: accent, u: m.u)
        }
        .padding(.horizontal, 8 * m.u)
        .padding(.vertical, 10 * m.u)
        .frame(width: m.width, height: m.height)
    }
}

// MARK: - Großes Foto

/// Schrift auf einem flachen dunklen Band über dem Foto, kein Verlauf.
private struct PhotoOverlayFace: View {
    let content: FaceContent
    let accent: Color
    let m: FaceMetrics

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 2 * m.u) {
                HStack(alignment: .firstTextBaseline, spacing: 4 * m.u) {
                    Text(verbatim: content.value)
                        .font(.system(size: 44 * m.u, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .widgetAccentable()
                    if let unit = content.unit {
                        Text(verbatim: unit)
                            .font(.system(size: 14 * m.u, weight: .semibold))
                            .foregroundStyle(accent)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                Text(verbatim: content.detail ?? content.caption)
                    .font(.system(size: 14 * m.u, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 12 * m.u)
            .padding(.vertical, 8 * m.u)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.black.opacity(0.55))
        }
        .frame(width: m.width, height: m.height)
    }
}

// MARK: - Keine Daten

private struct PlaceholderFace: View {
    let content: FaceContent
    let accent: Color
    let m: FaceMetrics

    var body: some View {
        VStack(alignment: .leading, spacing: 6 * m.u) {
            Text(verbatim: content.caption.uppercased())
                .font(.system(size: 11 * m.u, weight: .semibold))
                .tracking(0.8 * m.u)
                .foregroundStyle(Palette.inkDim)
                .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: content.symbol)
                .font(.system(size: 24 * m.u, weight: .semibold))
                .foregroundStyle(accent)
                .widgetAccentable()
            Text(verbatim: content.placeholder ?? "")
                .font(.system(size: 15 * m.u, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .lineLimit(4)
                .minimumScaleFactor(0.7)
        }
        .padding(13 * m.u)
        .frame(width: m.width, height: m.height, alignment: .topLeading)
    }
}
