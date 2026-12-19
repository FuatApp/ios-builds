import SwiftUI
import StudioKit

/// DER Charakter: Einmachglas mit Teig-Gesicht, komplett in SwiftUI gezeichnet
/// (Shapes/Gradients/Canvas — KEINE Bild-Assets). Stimmung, Füllstand, Glas-Optik und
/// Accessoire kommen von außen; Animationen laufen über EINE `TimelineView(.animation)`
/// mit deterministischen Zeit-Funktionen (ruckelfrei, ProMotion-tauglich, kein State).
/// `accessibilityReduceMotion` schaltet auf ein statisches Bild um.
struct JarView: View {
    let mood: StarterMood.Mood
    /// 0–100 → Teig-Füllstand (steigt nach Fütterung, sinkt danach).
    let healthPercent: Int
    let jarStyle: JarStyle
    let accessory: Accessory
    /// false = statisches Rendering (Share-Cards, Snapshots).
    var isAnimated: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if isAnimated && !reduceMotion {
                TimelineView(.animation) { timeline in
                    jar(time: timeline.date.timeIntervalSinceReferenceDate)
                }
            } else {
                jar(time: 1_234.5)   // fester Zeitpunkt → hübsches statisches Standbild
            }
        }
        .aspectRatio(0.78, contentMode: .fit)
        .accessibilityHidden(true)   // Der Zustand wird vom Parent als Satz vorgelesen.
    }

    // MARK: - Komposition

    private func jar(time: TimeInterval) -> some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let jarRect = CGRect(x: w * 0.07, y: h * 0.16, width: w * 0.86, height: h * 0.82)
            let fill = doughFillFraction
            let doughTopY = jarRect.maxY - jarRect.height * fill

            ZStack {
                glass(in: jarRect)
                dough(in: jarRect, doughTopY: doughTopY, time: time)
                bubbles(in: jarRect, doughTopY: doughTopY, time: time)
                face(in: jarRect, doughTopY: doughTopY, time: time)
                lid(in: jarRect, width: w, height: h)
                hatOverlay(in: jarRect, width: w, height: h)
                accessoryOverlay(in: jarRect, doughTopY: doughTopY, width: w)
                if mood == .sleeping { zzz(in: jarRect, time: time) }
                if mood == .birthday { confetti(in: CGRect(x: 0, y: 0, width: w, height: h), time: time) }
                if mood == .starving { speechBubble(in: jarRect, width: w) }
            }
            .scaleEffect(x: wobbleScaleX(time: time), y: wobbleScaleY(time: time),
                         anchor: .bottom)
            .rotationEffect(.degrees(growlRotation(time: time)), anchor: .bottom)
        }
    }

    /// Füllstand: nie leer (0.30), nie randvoll (0.78). Im Schlaf (Kühlschrank) nicht
    /// unter „satt ruhend" fallen — ein friedlich schlafendes, fast leeres Glas wäre
    /// optisch widersprüchlich.
    private var doughFillFraction: CGFloat {
        let base = 0.30 + 0.48 * CGFloat(max(0, min(100, healthPercent))) / 100
        return mood == .sleeping ? max(base, 0.48) : base
    }

    // MARK: - Glas

    private func glass(in rect: CGRect) -> some View {
        ZStack {
            JarShape()
                .fill(
                    LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.06)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
            // Lichtkante links.
            JarShape()
                .stroke(Color.primary.opacity(0.28), lineWidth: rect.width * 0.018)
            Capsule()
                .fill(Color.white.opacity(0.35))
                .frame(width: rect.width * 0.05, height: rect.height * 0.42)
                .offset(x: -rect.width * 0.33, y: rect.height * 0.06)
        }
        .frame(width: rect.width, height: rect.height)
        .position(x: rect.midX, y: rect.midY)
    }

    // MARK: - Teig

    private func dough(in rect: CGRect, doughTopY: CGFloat, time: TimeInterval) -> some View {
        let doughColor = Color(red: 0.93, green: 0.87, blue: 0.74)
        let doughShadow = Color(red: 0.83, green: 0.74, blue: 0.58)
        return ZStack {
            // Teig-Körper (im Glas geclippt).
            Rectangle()
                .fill(
                    LinearGradient(colors: [doughColor, doughShadow],
                                   startPoint: .top, endPoint: .bottom)
                )
                .frame(width: rect.width, height: rect.maxY - doughTopY)
                .position(x: rect.midX, y: (doughTopY + rect.maxY) / 2)
            // Leicht gewölbte Teig-Oberfläche.
            Ellipse()
                .fill(doughColor)
                .frame(width: rect.width, height: rect.height * 0.07)
                .position(x: rect.midX, y: doughTopY)
        }
        .clipShape(
            JarShape().path(in: rect)
        )
        .animation(.spring(response: 0.6, dampingFraction: 0.8), value: healthPercent)
    }

    // MARK: - Gesicht

    private func face(in rect: CGRect, doughTopY: CGFloat, time: TimeInterval) -> some View {
        let faceY = min(doughTopY + rect.height * 0.16, rect.maxY - rect.height * 0.18)
        let eyeDX = rect.width * 0.155
        let eyeY = faceY - rect.height * 0.025
        let mouthY = faceY + rect.height * 0.075
        let ink = Color(red: 0.36, green: 0.26, blue: 0.16)

        return ZStack {
            eye(at: CGPoint(x: rect.midX - eyeDX, y: eyeY), rect: rect, ink: ink, time: time)
            eye(at: CGPoint(x: rect.midX + eyeDX, y: eyeY), rect: rect, ink: ink, time: time)
            mouth(at: CGPoint(x: rect.midX, y: mouthY), rect: rect, ink: ink)
            if mood == .bubbly || mood == .birthday {
                // Rosige Wangen für die guten Tage.
                Circle().fill(Color.pink.opacity(0.25))
                    .frame(width: rect.width * 0.085)
                    .position(x: rect.midX - eyeDX * 1.55, y: mouthY - rect.height * 0.02)
                Circle().fill(Color.pink.opacity(0.25))
                    .frame(width: rect.width * 0.085)
                    .position(x: rect.midX + eyeDX * 1.55, y: mouthY - rect.height * 0.02)
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: mood)
    }

    @ViewBuilder
    private func eye(at point: CGPoint, rect: CGRect, ink: Color, time: TimeInterval) -> some View {
        let size = rect.width * (mood == .bubbly || mood == .birthday ? 0.11 : 0.085)
        switch mood {
        case .sleeping:
            // Geschlossene, entspannte Augen.
            ClosedEyeShape()
                .stroke(ink, style: StrokeStyle(lineWidth: rect.width * 0.02, lineCap: .round))
                .frame(width: size, height: size * 0.5)
                .position(point)
        case .starving:
            // X_X-artige müde Augen.
            CrossEyeShape()
                .stroke(ink, style: StrokeStyle(lineWidth: rect.width * 0.018, lineCap: .round))
                .frame(width: size * 0.8, height: size * 0.8)
                .position(point)
        default:
            ZStack {
                Circle().fill(Color.white)
                Circle().fill(ink)
                    .frame(width: size * 0.5)
                    .offset(y: size * 0.08)
                if mood == .bubbly || mood == .birthday {
                    Circle().fill(Color.white)
                        .frame(width: size * 0.16)
                        .offset(x: size * 0.12, y: -size * 0.08)
                }
                // Hängende Augenlider für peckish/hungry.
                if mood == .peckish || mood == .hungry {
                    EyelidShape(droop: mood == .hungry ? 0.5 : 0.32)
                        .fill(Color(red: 0.93, green: 0.87, blue: 0.74))
                }
            }
            .frame(width: size, height: size)
            .scaleEffect(y: blinkScale(time: time), anchor: .center)
            .position(point)
        }
    }

    @ViewBuilder
    private func mouth(at point: CGPoint, rect: CGRect, ink: Color) -> some View {
        let width = rect.width * 0.22
        switch mood {
        case .bubbly:
            SmileShape(curve: 0.75)
                .stroke(ink, style: StrokeStyle(lineWidth: rect.width * 0.022, lineCap: .round))
                .frame(width: width, height: rect.height * 0.055)
                .position(point)
        case .birthday:
            // Großer offener Freudenmund.
            Circle()
                .trim(from: 0, to: 0.5)
                .rotation(.degrees(0))
                .fill(ink)
                .frame(width: width * 0.7, height: width * 0.7)
                .position(x: point.x, y: point.y - width * 0.15)
        case .content:
            SmileShape(curve: 0.4)
                .stroke(ink, style: StrokeStyle(lineWidth: rect.width * 0.02, lineCap: .round))
                .frame(width: width * 0.8, height: rect.height * 0.04)
                .position(point)
        case .peckish, .sleeping:
            Capsule().fill(ink)
                .frame(width: width * 0.42, height: rect.width * 0.018)
                .position(point)
        case .hungry:
            // Schmollmund.
            SmileShape(curve: -0.5)
                .stroke(ink, style: StrokeStyle(lineWidth: rect.width * 0.02, lineCap: .round))
                .frame(width: width * 0.62, height: rect.height * 0.04)
                .position(point)
        case .starving:
            SmileShape(curve: -0.7)
                .stroke(ink, style: StrokeStyle(lineWidth: rect.width * 0.02, lineCap: .round))
                .frame(width: width * 0.55, height: rect.height * 0.045)
                .position(x: point.x, y: point.y + rect.height * 0.008)
        }
    }

    // MARK: - Deckel / Hüte

    @ViewBuilder
    private func lid(in rect: CGRect, width w: CGFloat, height h: CGFloat) -> some View {
        let neckW = rect.width * 0.72
        let lidY = rect.minY
        switch jarStyle {
        case .classic:
            // Metalldeckel.
            RoundedRectangle(cornerRadius: w * 0.03, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.78), Color(white: 0.58)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: neckW * 1.12, height: h * 0.075)
                .position(x: rect.midX, y: lidY - h * 0.028)
        case .cloth:
            // Tuch + Gummiband.
            ZStack {
                Ellipse()
                    .fill(Color(red: 0.87, green: 0.62, blue: 0.42).opacity(0.9))
                    .frame(width: neckW * 1.3, height: h * 0.10)
                ClothEdgeShape()
                    .fill(Color(red: 0.87, green: 0.62, blue: 0.42).opacity(0.9))
                    .frame(width: neckW * 1.3, height: h * 0.05)
                    .offset(y: h * 0.045)
                Capsule()
                    .fill(Color(red: 0.62, green: 0.30, blue: 0.25))
                    .frame(width: neckW * 1.08, height: h * 0.016)
                    .offset(y: h * 0.021)
            }
            .position(x: rect.midX, y: lidY - h * 0.022)
        case .modern:
            // Bügelglas: schmaler Glasdeckel + Bügel.
            ZStack {
                RoundedRectangle(cornerRadius: w * 0.02, style: .continuous)
                    .fill(Color.white.opacity(0.35))
                    .overlay(RoundedRectangle(cornerRadius: w * 0.02)
                        .stroke(Color.primary.opacity(0.3), lineWidth: w * 0.012))
                    .frame(width: neckW * 1.05, height: h * 0.05)
                Capsule()
                    .fill(Color(white: 0.6))
                    .frame(width: neckW * 0.5, height: h * 0.012)
                    .offset(y: -h * 0.032)
            }
            .position(x: rect.midX, y: lidY - h * 0.03)
        }
    }

    /// Nachtmütze (sleeping) bzw. Partyhut (birthday oder Accessoire) — sitzt auf dem Deckel.
    @ViewBuilder
    private func hatOverlay(in rect: CGRect, width w: CGFloat, height h: CGFloat) -> some View {
        let hatBaseY = rect.minY - h * 0.06
        if mood == .sleeping {
            NightcapShape()
                .fill(Color(red: 0.35, green: 0.42, blue: 0.68))
                .frame(width: rect.width * 0.55, height: h * 0.16)
                .position(x: rect.midX + rect.width * 0.06, y: hatBaseY - h * 0.055)
            Circle()
                .fill(Color.white.opacity(0.9))
                .frame(width: w * 0.05)
                .position(x: rect.midX + rect.width * 0.315, y: hatBaseY - h * 0.028)
        } else if mood == .birthday || accessory == .partyHat {
            PartyHatShape()
                .fill(LinearGradient(colors: [Color.pink, Color.orange],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: rect.width * 0.34, height: h * 0.16)
                .position(x: rect.midX, y: hatBaseY - h * 0.065)
            Circle()
                .fill(Color.yellow)
                .frame(width: w * 0.045)
                .position(x: rect.midX, y: hatBaseY - h * 0.145)
        } else if accessory == .chefHat {
            ChefHatShape()
                .fill(Color.white)
                .overlay(ChefHatShape().stroke(Color.primary.opacity(0.2), lineWidth: 1))
                .frame(width: rect.width * 0.5, height: h * 0.17)
                .position(x: rect.midX, y: hatBaseY - h * 0.07)
        }
    }

    /// Brille/Fliege — sitzen am Glas relativ zum Gesicht.
    @ViewBuilder
    private func accessoryOverlay(in rect: CGRect, doughTopY: CGFloat, width w: CGFloat) -> some View {
        let faceY = min(doughTopY + rect.height * 0.16, rect.maxY - rect.height * 0.18)
        let eyeDX = rect.width * 0.155
        switch accessory {
        case .glasses:
            let ink = Color(red: 0.20, green: 0.16, blue: 0.12)
            ZStack {
                Circle().stroke(ink, lineWidth: w * 0.016)
                    .frame(width: rect.width * 0.17)
                    .position(x: rect.midX - eyeDX, y: faceY - rect.height * 0.025)
                Circle().stroke(ink, lineWidth: w * 0.016)
                    .frame(width: rect.width * 0.17)
                    .position(x: rect.midX + eyeDX, y: faceY - rect.height * 0.025)
                Capsule().fill(ink)
                    .frame(width: eyeDX * 0.85, height: w * 0.014)
                    .position(x: rect.midX, y: faceY - rect.height * 0.035)
            }
        case .bowTie:
            BowTieShape()
                .fill(Color(red: 0.72, green: 0.20, blue: 0.24))
                .frame(width: rect.width * 0.26, height: rect.height * 0.075)
                .position(x: rect.midX, y: rect.minY + rect.height * 0.075)
        default:
            EmptyView()
        }
    }

    // MARK: - Partikel (Canvas)

    /// Aufsteigende Bläschen im Teig — Frequenz = Stimmung.
    private func bubbles(in rect: CGRect, doughTopY: CGFloat, time: TimeInterval) -> some View {
        let count = bubbleCount
        return Canvas { context, _ in
            guard count > 0 else { return }
            let doughHeight = rect.maxY - doughTopY
            for i in 0..<count {
                let seed = Double(i) * 12.9898
                let xFrac = fract(sin(seed) * 43_758.545)
                let speed = 0.06 + 0.10 * fract(sin(seed * 1.7) * 9_631.31)
                let phase = fract(time * speed + fract(seed * 7.13))
                let x = rect.minX + rect.width * (0.15 + 0.7 * xFrac)
                let y = rect.maxY - doughHeight * phase - rect.height * 0.03
                guard y > doughTopY + rect.height * 0.02 else { continue }
                let radius = rect.width * (0.012 + 0.02 * fract(sin(seed * 3.3) * 761.7))
                let alpha = 0.5 * (1 - phase) + 0.15
                context.stroke(
                    Path(ellipseIn: CGRect(x: x - radius, y: y - radius,
                                           width: radius * 2, height: radius * 2)),
                    with: .color(Color(red: 0.80, green: 0.70, blue: 0.52).opacity(alpha)),
                    lineWidth: rect.width * 0.008)
            }
        }
        .clipShape(JarShape().path(in: rect))
        .allowsHitTesting(false)
    }

    /// Zzz-Partikel im Kühlschrank-Schlaf.
    private func zzz(in rect: CGRect, time: TimeInterval) -> some View {
        Canvas { context, _ in
            for i in 0..<3 {
                let phase = fract(time * 0.22 + Double(i) * 0.33)
                let x = rect.midX + rect.width * (0.28 + 0.12 * phase + Double(i) * 0.04)
                let y = rect.minY + rect.height * (0.16 - 0.20 * phase)
                let size = rect.width * (0.05 + 0.035 * phase)
                let opacity = phase < 0.85 ? (1 - phase) : 0
                context.draw(
                    Text(verbatim: "z")
                        .font(.system(size: size, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.35, green: 0.42, blue: 0.68).opacity(opacity)),
                    at: CGPoint(x: x, y: y))
            }
        }
        .allowsHitTesting(false)
    }

    /// Konfetti am Geburtstag.
    private func confetti(in rect: CGRect, time: TimeInterval) -> some View {
        let colors: [Color] = [.pink, .orange, .yellow, .mint, .purple, .blue]
        return Canvas { context, _ in
            for i in 0..<26 {
                let seed = Double(i) * 4.717
                let xFrac = fract(sin(seed) * 43_758.545)
                let speed = 0.05 + 0.06 * fract(sin(seed * 2.1) * 1_337.7)
                let phase = fract(time * speed + fract(seed * 3.9))
                let x = rect.minX + rect.width * xFrac
                    + rect.width * 0.04 * sin(time * 1.4 + seed)
                let y = rect.minY + rect.height * phase
                let size = rect.width * (0.014 + 0.012 * fract(sin(seed * 5.3) * 971.3))
                var piece = context
                piece.translateBy(x: x, y: y)
                piece.rotate(by: .radians(time * 1.8 + seed))
                piece.fill(
                    Path(CGRect(x: -size / 2, y: -size / 4, width: size, height: size / 2)),
                    with: .color(colors[i % colors.count].opacity(1 - phase * 0.5)))
            }
        }
        .allowsHitTesting(false)
    }

    /// Sprechblase „Füttere mich!" beim Verhungern.
    private func speechBubble(in rect: CGRect, width w: CGFloat) -> some View {
        Text("jar.speech.feedMe")
            .font(.studioCaption.weight(.semibold))
            .foregroundStyle(Color(red: 0.36, green: 0.26, blue: 0.16))
            .padding(.horizontal, StudioSpacing.sm)
            .padding(.vertical, StudioSpacing.xs)
            .background {
                SpeechBubbleShape()
                    .fill(Color.white)
                    .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
            }
            .position(x: rect.midX + rect.width * 0.30, y: rect.minY + rect.height * 0.10)
    }

    // MARK: - Zeit-Funktionen (deterministisch, kein State)

    private var bubbleCount: Int {
        switch mood {
        case .bubbly, .birthday: return 11
        case .content: return 6
        case .peckish: return 3
        case .hungry: return 1
        case .starving, .sleeping: return 0
        }
    }

    /// Augen-Blinzeln zufällig alle ~3–7 s (deterministisch aus der Zeit, O(1) pro Frame).
    private func blinkScale(time: TimeInterval) -> CGFloat {
        guard time > 0 else { return 1 }
        // Festes 5-s-Raster; der Blinzel-Moment liegt pseudozufällig im Slot.
        let slotLength = 5.0
        let slot = (time / slotLength).rounded(.down)
        let seed = fract(sin(slot * 91.7) * 471.13)
        let blinkAt = 0.5 + 4.0 * seed
        let t = time - slot * slotLength
        return (t >= blinkAt && t < blinkAt + 0.12) ? 0.08 : 1
    }

    /// Sanftes Atmen/Wobbeln bei guter Laune.
    private func wobbleScaleY(time: TimeInterval) -> CGFloat {
        guard time > 0 else { return 1 }
        switch mood {
        case .bubbly, .birthday: return 1 + 0.012 * sin(time * 2.1)
        case .content: return 1 + 0.006 * sin(time * 1.6)
        default: return 1
        }
    }

    private func wobbleScaleX(time: TimeInterval) -> CGFloat {
        guard time > 0 else { return 1 }
        switch mood {
        case .bubbly, .birthday: return 1 - 0.008 * sin(time * 2.1)
        default: return 1
        }
    }

    /// „Knurr"-Wackeln alle paar Sekunden, wenn hungrig.
    private func growlRotation(time: TimeInterval) -> Double {
        guard time > 0, mood == .hungry || mood == .starving else { return 0 }
        let phase = fract(time / 4)
        guard phase < 0.1 else { return 0 }
        return sin(phase * 2 * .pi * 30) * (mood == .starving ? 1.0 : 1.6)
    }

    private func fract(_ value: Double) -> Double {
        value - value.rounded(.down)
    }
}

// MARK: - Shapes

/// Einmachglas-Silhouette: Hals → Schulter → gerade Seiten → runder Boden.
struct JarShape: Shape {
    func path(in rect: CGRect) -> Path {
        let neckW = rect.width * 0.72
        let neckX = rect.minX + (rect.width - neckW) / 2
        let shoulderY = rect.minY + rect.height * 0.13
        let r = rect.width * 0.10
        var p = Path()
        p.move(to: CGPoint(x: neckX, y: rect.minY))
        p.addCurve(to: CGPoint(x: rect.minX, y: shoulderY),
                   control1: CGPoint(x: neckX, y: rect.minY + rect.height * 0.05),
                   control2: CGPoint(x: rect.minX, y: shoulderY - rect.height * 0.06))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.maxY),
                       control: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - r),
                       control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: shoulderY))
        p.addCurve(to: CGPoint(x: neckX + neckW, y: rect.minY),
                   control1: CGPoint(x: rect.maxX, y: shoulderY - rect.height * 0.06),
                   control2: CGPoint(x: neckX + neckW, y: rect.minY + rect.height * 0.05))
        p.closeSubpath()
        return p
    }
}

/// Lächeln (curve > 0) bzw. Schmollen (curve < 0).
struct SmileShape: Shape {
    var curve: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY),
                       control: CGPoint(x: rect.midX, y: rect.midY + rect.height * curve * 2))
        return p
    }
}

/// Entspannt geschlossenes Auge (nach unten gebogener Strich).
struct ClosedEyeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY),
                       control: CGPoint(x: rect.midX, y: rect.maxY))
        return p
    }
}

/// X_X-Auge (zwei gekreuzte Striche).
struct CrossEyeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        return p
    }
}

/// Hängendes Augenlid — deckt den oberen Teil des Auges teigfarben ab.
struct EyelidShape: Shape {
    /// 0…1: Anteil des Auges, der bedeckt ist.
    var droop: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.addRect(CGRect(x: rect.minX - 1, y: rect.minY - 1,
                         width: rect.width + 2, height: rect.height * droop + 1))
        return p
    }
}

/// Gezackte Tuchkante (JarStyle .cloth).
struct ClothEdgeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let waves = 7
        let step = rect.width / CGFloat(waves)
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        for i in 0..<waves {
            let x0 = rect.minX + CGFloat(i) * step
            p.addQuadCurve(to: CGPoint(x: x0 + step, y: rect.minY),
                           control: CGPoint(x: x0 + step / 2, y: rect.maxY))
        }
        p.closeSubpath()
        return p
    }
}

/// Partyhut (Kegel).
struct PartyHatShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// Nachtmütze (schräg umgeknickter Kegel).
struct NightcapShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.25),
                       control: CGPoint(x: rect.midX * 0.9, y: rect.minY - rect.height * 0.15))
        p.addQuadCurve(to: CGPoint(x: rect.minX + rect.width * 0.78, y: rect.maxY),
                       control: CGPoint(x: rect.midX, y: rect.midY))
        p.closeSubpath()
        return p
    }
}

/// Kochmütze (drei Wolkenbögen auf einem Bund).
struct ChefHatShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let bandH = rect.height * 0.24
        let cloudBottom = rect.maxY - bandH
        p.move(to: CGPoint(x: rect.minX + rect.width * 0.12, y: cloudBottom))
        p.addArc(center: CGPoint(x: rect.minX + rect.width * 0.22, y: cloudBottom - rect.height * 0.22),
                 radius: rect.width * 0.16, startAngle: .degrees(120), endAngle: .degrees(280),
                 clockwise: false)
        p.addArc(center: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.28),
                 radius: rect.width * 0.20, startAngle: .degrees(180), endAngle: .degrees(0),
                 clockwise: false)
        p.addArc(center: CGPoint(x: rect.maxX - rect.width * 0.22, y: cloudBottom - rect.height * 0.22),
                 radius: rect.width * 0.16, startAngle: .degrees(260), endAngle: .degrees(60),
                 clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.12, y: cloudBottom))
        p.addRect(CGRect(x: rect.minX + rect.width * 0.12, y: cloudBottom,
                         width: rect.width * 0.76, height: bandH))
        return p
    }
}

/// Fliege (zwei Dreiecke + Knoten).
struct BowTieShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        p.move(to: CGPoint(x: rect.midX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        p.addEllipse(in: CGRect(x: rect.midX - rect.height * 0.18,
                                y: rect.midY - rect.height * 0.18,
                                width: rect.height * 0.36, height: rect.height * 0.36))
        return p
    }
}

/// Sprechblase mit kleinem Zipfel unten links.
struct SpeechBubbleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let r = rect.height * 0.4
        var p = Path(roundedRect: rect, cornerRadius: r)
        p.move(to: CGPoint(x: rect.minX + rect.width * 0.18, y: rect.maxY - 1))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.maxY + rect.height * 0.35))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.34, y: rect.maxY - 1))
        p.closeSubpath()
        return p
    }
}
