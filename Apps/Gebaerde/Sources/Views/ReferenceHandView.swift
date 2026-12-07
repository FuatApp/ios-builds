import SwiftUI
import UIKit
import GebaerdeCore

/// Referenzhand als feine Linienzeichnung aus denselben Gelenkdaten wie die Vorlagen.
/// Bewegte Buchstaben laufen als Bildfolge (bei „Bewegung reduzieren“: Start, Ziel und Bahn).
struct ReferenceHandView: View {
    let frames: [[CGPoint]]
    var mirrored: Bool
    var animate: Bool = true
    var lineColor: Color = PetrolPaper.petrol
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if frames.count > 1, animate, !reduceMotion {
            TimelineView(.periodic(from: .now, by: 1.0 / 15.0)) { context in
                let i = Self.frameIndex(context.date, count: frames.count)
                canvas(current: frames[i], showPath: true)
            }
        } else {
            canvas(current: frames.first ?? [], showPath: frames.count > 1, ghost: frames.count > 1 ? frames.last : nil)
        }
    }

    static func frameIndex(_ date: Date, count: Int) -> Int {
        let cycle = count + 10
        let i = Int(date.timeIntervalSinceReferenceDate * 15) % cycle
        return min(i, count - 1)
    }

    private func canvas(current: [CGPoint], showPath: Bool, ghost: [CGPoint]? = nil) -> some View {
        Canvas { ctx, size in
            guard current.count == 21 else { return }
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: size.width * 0.08, dy: size.height * 0.08)
            let b = PoseGeometry.bounds(frames)
            if showPath {
                let path = frames.map { PoseGeometry.fit($0, in: rect, bounds: b, mirrored: mirrored)[8] }
                var line = Path()
                line.addLines(path)
                ctx.stroke(line, with: .color(PetrolPaper.copper), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [4, 6]))
            }
            if let ghost {
                draw(PoseGeometry.fit(ghost, in: rect, bounds: b, mirrored: mirrored), in: &ctx, alpha: 0.3)
            }
            draw(PoseGeometry.fit(current, in: rect, bounds: b, mirrored: mirrored), in: &ctx, alpha: 1)
        }
    }

    private func draw(_ p: [CGPoint], in ctx: inout GraphicsContext, alpha: Double) {
        var palm = Path()
        palm.addLines(HandBones.palm.map { p[$0] })
        palm.closeSubpath()
        ctx.fill(palm, with: .color(lineColor.opacity(0.08 * alpha)))

        var bones = Path()
        for (a, b) in HandBones.pairs {
            bones.move(to: p[a])
            bones.addLine(to: p[b])
        }
        ctx.stroke(bones, with: .color(lineColor.opacity(alpha)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
        for (i, pt) in p.enumerated() {
            let r: CGFloat = HandBones.tips.contains(i) ? 5 : 3
            let dot = Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
            ctx.fill(dot, with: .color((HandBones.tips.contains(i) ? PetrolPaper.copper : lineColor).opacity(alpha)))
        }
    }
}

/// Blickwinkel der gerenderten Referenzhand (Bilder aus tools/fingra_render_hands.py,
/// Asset-Ordner ReferenceHands im Katalog).
enum HandAngle: String, CaseIterable, Identifiable {
    case front, side, above

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .front: return "reference.angle.front"
        case .side: return "reference.angle.side"
        case .above: return "reference.angle.above"
        }
    }

    /// Asset-Name wie im Render-Skript: hand-<alphabet>-<token>-<winkel>, Umlaute als AE/OE/UE.
    static func assetName(_ alphabet: Alphabet, _ glyph: String, _ angle: HandAngle) -> String {
        let token = ["Ä": "AE", "Ö": "OE", "Ü": "UE"][glyph] ?? glyph
        return "hand-\(alphabet.rawValue)-\(token)-\(angle.rawValue)"
    }
}

/// 3D-Render der Referenzhand (Endpose, bei Bewegung mit Bahnpfeil). Spiegeln für Linkshänder
/// per horizontalem Flip. Fehlt ein Bild, zeigt die Ansicht die Linienzeichnung.
struct RenderedHandView: View {
    let alphabet: Alphabet
    let glyph: String
    let angle: HandAngle
    let mirrored: Bool
    let fallback: [[CGPoint]]

    var body: some View {
        if let image = UIImage(named: HandAngle.assetName(alphabet, glyph, angle)) {
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .scaleEffect(x: mirrored ? -1 : 1, y: 1)
                .accessibilityHidden(true)
        } else {
            ReferenceHandView(frames: fallback, mirrored: mirrored)
        }
    }
}

/// Großansicht eines Buchstabens: 3D-Hand in drei Blickwinkeln, Beschreibung, Spiegel-Schalter.
struct ReferenceSheet: View {
    let letter: LetterTemplate
    @EnvironmentObject private var model: FingraModel
    @Environment(\.dismiss) private var dismiss
    @State private var angle: HandAngle = .front

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: letter.glyph)
                            .font(Letterface.display(.largeTitle))
                        Text(verbatim: letter.alphabet.short)
                            .font(Letterface.caps)
                            .foregroundStyle(PetrolPaper.graphiteSoft)
                    }
                    RenderedHandView(alphabet: letter.alphabet, glyph: letter.glyph, angle: angle,
                                     mirrored: model.mirrorReference,
                                     fallback: model.poses.reference(letter.alphabet, letter.glyph))
                        .frame(height: 300)
                        .frame(maxWidth: .infinity)
                        .paperCard(fill: PetrolPaper.paperDeep)
                        .accessibilityElement()
                        .accessibilityLabel(Text(Lang.pick(de: letter.descriptionDE, en: letter.descriptionEN)))
                        .accessibilityIdentifier("reference.drawing")
                    Picker("reference.angle", selection: $angle) {
                        ForEach(HandAngle.allCases) { a in
                            Text(a.title).tag(a)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("reference.angle")
                    Text(verbatim: Lang.pick(de: letter.descriptionDE, en: letter.descriptionEN))
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                    if letter.isMotion {
                        Label("reference.motion", systemImage: "arrow.turn.down.right")
                            .font(.callout)
                            .foregroundStyle(PetrolPaper.copper)
                    }
                    Toggle("prefs.mirror", isOn: $model.mirrorReference)
                        .tint(PetrolPaper.petrol)
                    if letter.certainty == .mittel {
                        Text("reference.certainty.medium")
                            .font(.footnote)
                            .foregroundStyle(PetrolPaper.graphiteSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(20)
            }
            .background(PetrolPaper.paper.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("ui.done") { dismiss() }
                        .accessibilityIdentifier("reference.done")
                }
            }
        }
    }
}
