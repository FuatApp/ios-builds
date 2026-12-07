import CoreGraphics
import Foundation
import GebaerdeCore

/// Referenzposen aus ReferencePoses.json (erzeugt von tools/fingra_poses.py aus denselben
/// Gelenkdaten wie die Vorlagen). Dient der gezeichneten Referenzhand und, im Simulator,
/// als Ersatz für die Kamera.
struct PoseBook {
    /// Alphabet → Buchstabe → 21 Punkte (y nach oben).
    let still: [String: [String: [CGPoint]]]
    /// Alphabet → Buchstabe → Bildfolge.
    let motion: [String: [String: [[CGPoint]]]]

    static let empty = PoseBook(still: [:], motion: [:])

    static func bundled(_ bundle: Bundle = .main) -> PoseBook {
        guard let url = bundle.url(forResource: "ReferencePoses", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode(Raw.self, from: data) else { return .empty }
        func pts(_ xy: [[Double]]) -> [CGPoint] { xy.map { CGPoint(x: $0[0], y: $0[1]) } }
        return PoseBook(
            still: raw.static.mapValues { $0.mapValues(pts) },
            motion: raw.motion.mapValues { $0.mapValues { $0.map(pts) } }
        )
    }

    func pose(_ alphabet: Alphabet, _ glyph: String) -> [CGPoint]? {
        still[alphabet.rawValue]?[glyph]
    }

    func frames(_ alphabet: Alphabet, _ glyph: String) -> [[CGPoint]]? {
        motion[alphabet.rawValue]?[glyph]
    }

    /// Bildfolge für die Referenzhand: bewegte Buchstaben als Folge, sonst ein Einzelbild.
    func reference(_ alphabet: Alphabet, _ glyph: String) -> [[CGPoint]] {
        if let f = frames(alphabet, glyph), !f.isEmpty { return f }
        if let p = pose(alphabet, glyph) { return [p] }
        return []
    }

    private struct Raw: Decodable {
        let `static`: [String: [String: [[Double]]]]
        let motion: [String: [String: [[[Double]]]]]
    }
}

/// Eine erkannte Hand für Bewertung (Pixelpunkte, y oben) und Anzeige (normiert, y unten).
struct TrackedHand: Sendable {
    var observation: HandObservation
    /// 21 Punkte, 0…1, Ursprung oben links, im Bildraum.
    var normalized: [CGPoint]
    /// Bildgröße der Kamera; `nil` = `normalized` bezieht sich direkt auf die Ansicht.
    var imageSize: CGSize?
}

/// Knochen der Hand als Punktpaare (Indizes in Vision-Reihenfolge).
enum HandBones {
    static let pairs: [(Int, Int)] = [
        (0, 1), (1, 2), (2, 3), (3, 4),
        (0, 5), (5, 6), (6, 7), (7, 8),
        (0, 9), (9, 10), (10, 11), (11, 12),
        (0, 13), (13, 14), (14, 15), (15, 16),
        (0, 17), (17, 18), (18, 19), (19, 20),
        (5, 9), (9, 13), (13, 17),
    ]
    static let palm: [Int] = [0, 1, 5, 9, 13, 17]
    static let tips: Set<Int> = [4, 8, 12, 16, 20]
}

enum PoseGeometry {
    /// Begrenzungsrahmen mehrerer Bilder (y nach oben).
    static func bounds(_ frames: [[CGPoint]]) -> CGRect {
        let all = frames.flatMap { $0 }
        guard let first = all.first else { return .zero }
        var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
        for p in all {
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// Punkte (y oben) in ein Rechteck einpassen (y unten), optional gespiegelt.
    static func fit(_ points: [CGPoint], in rect: CGRect, bounds b: CGRect, mirrored: Bool) -> [CGPoint] {
        let span = max(b.width, b.height, 1e-6)
        let scale = min(rect.width, rect.height) / span
        let cx = b.midX, cy = b.midY
        return points.map { p in
            let dx = (p.x - cx) * scale * (mirrored ? -1 : 1)
            let dy = (p.y - cy) * scale
            return CGPoint(x: rect.midX + dx, y: rect.midY - dy)
        }
    }
}
