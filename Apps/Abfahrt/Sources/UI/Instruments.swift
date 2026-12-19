import SwiftUI

// Gestaltungsbausteine der Instrumententafel: Skalenstriche, Bogenskala, Abschnitte.
// Keine Verläufe, keine Glasflächen — flaches Anthrazit, Bernstein nur als Zeigerlicht.

/// Lokalisierter Text aus Localizable.strings.
func L(_ key: String) -> String { NSLocalizedString(key, comment: "") }

/// Lokalisierter Text mit Formatargumenten (%@, %d …).
func LF(_ key: String, _ args: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), locale: Locale.current, arguments: args)
}

/// Eine waagrechte Skala feiner Striche; jeder `majorEvery`-te ist länger.
/// `lit` (0…1) = Anteil der beleuchteten Striche von links.
struct ScaleTicks: View {
    var count: Int = 41
    var majorEvery: Int = 5
    var lit: Double = 1
    var height: CGFloat = 9

    var body: some View {
        Canvas { ctx, size in
            guard count > 1 else { return }
            let step = (size.width - 1) / CGFloat(count - 1)
            for i in 0..<count {
                let x = 0.5 + CGFloat(i) * step
                let major = i % majorEvery == 0
                let h = major ? size.height : size.height * 0.45
                var p = Path()
                p.move(to: CGPoint(x: x, y: size.height))
                p.addLine(to: CGPoint(x: x, y: size.height - h))
                let on = Double(i) / Double(count - 1) <= lit + 0.0001
                let color: Color = on ? (major ? Palette.amber : Palette.amberDim) : Palette.scaleOff
                ctx.stroke(p, with: .color(color), lineWidth: major ? 1.2 : 0.7)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Bogenskala wie ein Rundinstrument (270°), beleuchtet bis `fraction`.
struct ArcScale: View, Animatable {
    var fraction: Double
    var ticks: Int = 54
    var majorEvery: Int = 6

    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) / 2 - 1
            for i in 0...ticks {
                let t = Double(i) / Double(ticks)
                let a = (135.0 + 270.0 * t) * Double.pi / 180
                let major = i % majorEvery == 0
                let inner = r - (major ? 13 : 6)
                var p = Path()
                p.move(to: CGPoint(x: c.x + CGFloat(cos(a)) * inner, y: c.y + CGFloat(sin(a)) * inner))
                p.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r))
                let on = t <= fraction + 0.0001 && fraction > 0
                ctx.stroke(p, with: .color(on ? Palette.amber : Palette.scaleOff), lineWidth: major ? 2 : 1)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Abschnitt: kleine Versal-Beschriftung, Skala darunter, dann Inhalt. Keine Karte.
struct InstrumentSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title.uppercased())
                    .font(.caption.weight(.semibold))
                    .tracking(1.6)
                    .foregroundStyle(Palette.inkDim)
                ScaleTicks(count: 61, majorEvery: 10, lit: 0, height: 6)
            }
            content
        }
    }
}

/// Abgesetzte Fläche: etwas helleres Anthrazit mit Haarlinie, kleine Ecken.
struct RaisedPlate: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Palette.panelRaised, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Palette.scaleOff.opacity(0.45), lineWidth: 0.5))
    }
}

extension View {
    func raisedPlate() -> some View { modifier(RaisedPlate()) }

    /// Bildschirm-Wurzel für UI-Tests: eigener Container, Kinder behalten ihre IDs.
    func screenRoot(_ id: String) -> some View {
        accessibilityElement(children: .contain).accessibilityIdentifier(id)
    }
}

/// Bildschirmhintergrund + Wurzel-ID.
struct ScreenFrame<Content: View>: View {
    let id: String
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            Palette.panel.ignoresSafeArea()
            content
        }
        .screenRoot(id)
    }
}

/// Hauptknopf: Bernstein-Rahmen, kein Verlauf.
struct AmberButtonStyle: ButtonStyle {
    var filled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(filled ? Palette.panel : Palette.amber)
            .background(filled ? Palette.amber : Color.clear,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Palette.amber, lineWidth: filled ? 0 : 1))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// Kleines Pro-Schild (Versalien, Haarlinie).
struct ProBadge: View {
    var body: some View {
        Text("pro.badge")
            .font(.caption2.weight(.bold))
            .tracking(1.2)
            .foregroundStyle(Palette.amber)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .overlay(Capsule().strokeBorder(Palette.amber, lineWidth: 0.8))
    }
}

/// Formatierungen (Ziffern immer monospacedDigit in der Darstellung).
enum Fmt {
    static func clock(_ date: Date, style: ClockStyle) -> String {
        switch style {
        case .system:
            return date.formatted(date: .omitted, time: .shortened)
        case .h24:
            let f = DateFormatter()
            f.locale = Locale.current
            f.dateFormat = "HH:mm"
            return f.string(from: date)
        case .h12:
            let f = DateFormatter()
            f.locale = Locale.current
            f.dateFormat = "h:mm a"
            return f.string(from: date)
        }
    }

    static func duration(_ seconds: TimeInterval) -> String {
        DurationText.short(seconds)
    }

    static func temperature(_ celsius: Double) -> String {
        let f = MeasurementFormatter()
        f.unitStyle = .short
        f.numberFormatter.maximumFractionDigits = 0
        return f.string(from: Measurement(value: celsius, unit: UnitTemperature.celsius))
    }

    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}
