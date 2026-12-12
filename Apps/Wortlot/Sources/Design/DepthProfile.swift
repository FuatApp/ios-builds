import SwiftUI
import LotCore

/// Namen und Texte der sieben Tiefenstufen (Flachwasser … Tiefsee).
enum DepthWords {
    static let names = ["depth.stage.0", "depth.stage.1", "depth.stage.2", "depth.stage.3",
                        "depth.stage.4", "depth.stage.5", "depth.stage.6"]
    static let notes = ["depth.note.0", "depth.note.1", "depth.note.2", "depth.note.3",
                        "depth.note.4", "depth.note.5", "depth.note.6"]

    static func name(_ stage: Int) -> String { Lingo.t(names[min(max(stage, 0), names.count - 1)]) }
    static func note(_ stage: Int) -> String { Lingo.t(notes[min(max(stage, 0), notes.count - 1)]) }
}

/// Querschnitt wie auf einer Seekarte: nach rechts seltenere Wörter (log. Rang), die Linie zeigt den Anteil,
/// den du kennst; die Fläche darunter ist dein Wortschatz, das rote Lot markiert die Kante.
struct DepthProfile: View {
    let reading: SoundingReading
    let bands: [SoundingBand]
    var showsLabels = true

    var body: some View {
        Canvas { context, size in
            guard bands.count == reading.shares.count, let first = bands.first, let last = bands.last else { return }
            // Die ersten 300 Ränge kennt praktisch jeder; sie würden sonst die halbe Achse füllen.
            let left = log(Double(max(300, first.rankFrom)))
            let right = log(Double(max(2, last.rankTo)))
            let span = max(0.001, right - left)
            let labelRoom: CGFloat = showsLabels ? 18 : 0
            let height = size.height - labelRoom
            func x(_ logRank: Double) -> CGFloat { min(size.width, max(0, CGFloat((logRank - left) / span) * size.width)) }
            func y(_ share: Double) -> CGFloat { height * CGFloat(1 - share) }

            var curve = Path()
            curve.move(to: CGPoint(x: 0, y: y(1)))
            for (band, share) in zip(bands, reading.shares) {
                curve.addLine(to: CGPoint(x: x(band.logMiddle), y: y(share)))
            }
            curve.addLine(to: CGPoint(x: size.width, y: y(reading.shares.last ?? 0)))

            var area = curve
            area.addLine(to: CGPoint(x: size.width, y: height))
            area.addLine(to: CGPoint(x: 0, y: height))
            area.closeSubpath()
            context.fill(area, with: .color(ChartHue.deep.opacity(0.16)))

            // Isobathen: feine Linien in festen Anteilen.
            for level in [0.25, 0.5, 0.75] {
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y(level)))
                line.addLine(to: CGPoint(x: size.width, y: y(level)))
                context.stroke(line, with: .color(ChartHue.hairline), style: StrokeStyle(lineWidth: 0.6, dash: [2, 4]))
            }
            context.stroke(curve, with: .color(ChartHue.deep), lineWidth: 2)

            // Lot an der Kante.
            let edgeX = x(log(Double(max(1, reading.edgeRank))))
            var plumb = Path()
            plumb.move(to: CGPoint(x: edgeX, y: 0))
            plumb.addLine(to: CGPoint(x: edgeX, y: y(0.5)))
            context.stroke(plumb, with: .color(ChartHue.pencil), lineWidth: 1.2)
            let weight = Path(roundedRect: CGRect(x: edgeX - 4, y: y(0.5) - 2, width: 8, height: 14), cornerRadius: 4)
            context.fill(weight, with: .color(ChartHue.pencil))

            var floor = Path()
            floor.move(to: CGPoint(x: 0, y: height))
            floor.addLine(to: CGPoint(x: size.width, y: height))
            context.stroke(floor, with: .color(ChartHue.ink), lineWidth: 0.8)

            guard showsLabels else { return }
            for tick in [1_000, 10_000, 50_000] where Double(tick) > exp(left) && Double(tick) < exp(right) {
                let tx = min(size.width - 22, max(22, x(log(Double(tick)))))
                let label = Text(verbatim: Lingo.count(tick)).font(Letter.sounding(9)).foregroundColor(ChartHue.faint)
                context.draw(label, at: CGPoint(x: tx, y: height + 9), anchor: .center)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Lingo.f("profile.a11y", Lingo.count(reading.edgeShown)))
    }
}
