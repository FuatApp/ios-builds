import SwiftUI

/// Das Glas: je geschafftem Tag ein Würfel, von unten gestapelt, leicht schief wie von Hand hineingelegt.
/// Ausrutscher liegen als kleine Korallen-Splitter obenauf. Reines Canvas-Zeichnen, keine Bilddateien.
struct JarPicture: View {
    let kept: Int
    let slips: Int
    let capacity: Int
    var glass: Color = JarInk.sugar

    var body: some View {
        Canvas { context, size in
            let layout = JarLayout(capacity: capacity, size: size)
            drawGlass(&context, layout)
            for index in 0..<min(kept, layout.columns * layout.rows) {
                drawCube(&context, layout, index: index)
            }
            for index in 0..<min(slips, 6) {
                drawShard(&context, layout, index: index, above: min(kept, layout.columns * layout.rows))
            }
        }
        .aspectRatio(0.78, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(Text(String(format: String(localized: "jar.picture.a11y"), kept, capacity)))
    }

    private func drawGlass(_ context: inout GraphicsContext, _ layout: JarLayout) {
        let body = Path(roundedRect: layout.body, cornerSize: CGSize(width: layout.body.width * 0.16, height: layout.body.width * 0.16), style: .continuous)
        context.fill(body, with: .color(glass.opacity(0.06)))
        context.stroke(body, with: .color(glass.opacity(0.75)), lineWidth: max(2, layout.body.width * 0.018))
        let neck = Path(roundedRect: layout.neck, cornerRadius: layout.neck.height * 0.25)
        context.stroke(neck, with: .color(glass.opacity(0.75)), lineWidth: max(2, layout.body.width * 0.018))
        let lid = Path(roundedRect: layout.lid, cornerRadius: layout.lid.height * 0.3)
        context.fill(lid, with: .color(JarInk.mint.opacity(0.9)))
        // Glanzstreifen links
        var shine = Path()
        let x = layout.body.minX + layout.body.width * 0.1
        shine.move(to: CGPoint(x: x, y: layout.body.minY + layout.body.height * 0.18))
        shine.addLine(to: CGPoint(x: x, y: layout.body.minY + layout.body.height * 0.55))
        context.stroke(shine, with: .color(glass.opacity(0.35)), style: StrokeStyle(lineWidth: layout.body.width * 0.025, lineCap: .round))
    }

    private func drawCube(_ context: inout GraphicsContext, _ layout: JarLayout, index: Int) {
        let rect = layout.cell(index)
        let tilt = Angle.degrees(JarLayout.wobble(index) * 9)
        var cube = context
        cube.translateBy(x: rect.midX, y: rect.midY)
        cube.rotate(by: tilt)
        let side = rect.width * 0.84
        let face = CGRect(x: -side / 2, y: -side / 2, width: side, height: side)
        cube.fill(Path(roundedRect: face, cornerRadius: side * 0.18), with: .color(JarInk.mint))
        let top = CGRect(x: -side / 2, y: -side / 2, width: side, height: side * 0.28)
        cube.fill(Path(roundedRect: top, cornerRadius: side * 0.18), with: .color(JarInk.sugar.opacity(0.55)))
    }

    private func drawShard(_ context: inout GraphicsContext, _ layout: JarLayout, index: Int, above filled: Int) {
        let base = layout.cell(filled + index)
        var shard = Path()
        let s = base.width * 0.42
        shard.move(to: CGPoint(x: base.midX - s / 2, y: base.maxY - s * 0.2))
        shard.addLine(to: CGPoint(x: base.midX + s / 2, y: base.maxY - s * 0.45))
        shard.addLine(to: CGPoint(x: base.midX + s * 0.1, y: base.maxY - s))
        shard.closeSubpath()
        context.fill(shard, with: .color(JarInk.coral))
    }
}

/// Geometrie des Glases für eine Kapazität. Getrennt vom Zeichnen, damit Karte und Bildschirm gleich aussehen.
struct JarLayout {
    let columns: Int
    let rows: Int
    let body: CGRect
    let neck: CGRect
    let lid: CGRect
    private let cellSize: CGFloat
    private let inner: CGRect

    init(capacity: Int, size: CGSize) {
        let wanted = max(1, capacity)
        columns = wanted <= 20 ? 4 : (wanted <= 35 ? 5 : 6)
        rows = Int((Double(wanted) / Double(columns)).rounded(.up))
        let width = size.width
        let lidHeight = size.height * 0.07
        lid = CGRect(x: width * 0.2, y: 0, width: width * 0.6, height: lidHeight)
        neck = CGRect(x: width * 0.24, y: lidHeight, width: width * 0.52, height: size.height * 0.06)
        body = CGRect(x: width * 0.04, y: neck.maxY, width: width * 0.92, height: size.height - neck.maxY - 2)
        let pad = body.width * 0.09
        inner = body.insetBy(dx: pad, dy: pad)
        cellSize = min(inner.width / CGFloat(columns), inner.height / CGFloat(rows))
    }

    /// Feld eines Würfels, Index 0 unten links, zeilenweise nach oben.
    func cell(_ index: Int) -> CGRect {
        let row = index / columns
        let column = index % columns
        let used = cellSize * CGFloat(columns)
        let x = inner.minX + (inner.width - used) / 2 + CGFloat(column) * cellSize
        let y = inner.maxY - CGFloat(row + 1) * cellSize
        return CGRect(x: x, y: y, width: cellSize, height: cellSize)
    }

    /// Feste Pseudo-Schräglage −1…1 je Würfel (gleich bei jedem Zeichnen).
    static func wobble(_ index: Int) -> Double {
        let raw = sin(Double(index) * 12.9898 + 4.1) * 43_758.5453
        return (raw - raw.rounded(.down)) * 2 - 1
    }
}
