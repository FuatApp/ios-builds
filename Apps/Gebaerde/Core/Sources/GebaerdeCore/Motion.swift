import Foundation

/// Bewertung bewegter Buchstaben (J, Z, DGS-Umlaute): Handform am Anfang + Bahn eines Punktes.
public struct MotionResult: Sendable {
    public let shape: LetterScore
    public let pathScore: Double
    /// Größte Ausdehnung der Bahn in Handflächenlängen.
    public let extent: Double
    public let total: Double

    public var passed: Bool { shape.passed && pathScore >= GeometryConstants.passScore }
    public var tooSmall: Bool { pathScore == 0 }
}

public enum MotionMatcher {
    static let samples = 24

    /// Gleichmäßig nach Bogenlänge neu abtasten.
    static func resample(_ path: [Vec2], n: Int = samples) -> [Vec2] {
        guard let first = path.first else { return [] }
        var seg: [Double] = []
        for i in 0..<(path.count - 1) { seg.append((path[i + 1] - path[i]).length) }
        let total = seg.reduce(0, +)
        if total < 1e-12 { return Array(repeating: first, count: n) }
        var cum: [Double] = [0]
        for s in seg { cum.append(cum.last! + s) }
        var out: [Vec2] = []
        for k in 0..<n {
            let t = total * Double(k) / Double(n - 1)
            // wie numpy.searchsorted(cum, t, side="right") - 1
            var idx = cum.firstIndex(where: { $0 > t }) ?? cum.count
            idx = min(idx - 1, seg.count - 1)
            let a = seg[idx] > 0 ? (t - cum[idx]) / seg[idx] : 0
            out.append(path[idx] + (path[idx + 1] - path[idx]) * a)
        }
        return out
    }

    /// Schwerpunkt auf 0, mittlerer Radius auf 1.
    static func normalize(_ p: [Vec2]) -> [Vec2] {
        let n = Double(p.count)
        let c = p.reduce(Vec2.zero, +) / n
        let q = p.map { $0 - c }
        let r = sqrt(q.map { $0.dot($0) }.reduce(0, +) / n)
        return r > 1e-12 ? q.map { $0 / r } : q
    }

    static func median(_ xs: [Double]) -> Double {
        let s = xs.sorted()
        let n = s.count
        guard n > 0 else { return 0 }
        return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
    }

    /// Bahnvergleich in beiden Spiegelrichtungen (linke/rechte Hand, Frontkamera).
    public static func pathScore(_ frames: [HandObservation], _ m: MotionSpec) -> (score: Double, extent: Double, mirrored: Bool) {
        let palm = median(frames.compactMap { HandFrame($0)?.palmLength })
        guard palm > 1e-9 else { return (0, 0, false) }
        let traj = frames.map { $0[m.track] / palm }
        let xs = traj.map(\.x), ys = traj.map(\.y)
        let extent = max(xs.max()! - xs.min()!, ys.max()! - ys.min()!)
        if extent < m.minExtent { return (0, extent, false) }
        let a = normalize(resample(traj))
        let tpl = normalize(resample(m.path))
        var best = Double.infinity
        var mirrored = false
        for mir in [false, true] {
            let t = mir ? tpl.map { Vec2(-$0.x, $0.y) } : tpl
            var d = 0.0
            for i in 0..<a.count { d += (a[i] - t[i]).length }
            d /= Double(a.count)
            if d < best {
                best = d
                mirrored = mir
            }
        }
        let s = exp(-0.5 * pow(best / GeometryConstants.motionTol, 2))
        return (s, extent, mirrored)
    }

    /// Mittlere Merkmale des ersten Viertels der Aufnahme (Anfangshandform).
    public static func startShape(_ frames: [HandObservation], calibration: Calibration? = nil) -> FeatureVector? {
        let k = max(1, frames.count / 4)
        let fs = frames.prefix(k).compactMap { FeatureExtractor.features($0, calibration: calibration) }
        guard !fs.isEmpty else { return nil }
        var mean = FeatureVector()
        for f in Feature.allCases {
            mean[f] = fs.map { $0[f] }.reduce(0, +) / Double(fs.count)
        }
        return mean
    }

    public static func evaluate(_ frames: [HandObservation], letter: LetterTemplate,
                                calibration: Calibration? = nil) -> MotionResult? {
        guard let m = letter.motion, !frames.isEmpty,
              let start = startShape(frames, calibration: calibration) else { return nil }
        let shape = Matcher.score(start, letter)
        let p = pathScore(frames, m)
        return MotionResult(shape: shape, pathScore: p.score, extent: p.extent,
                            total: sqrt(shape.score * p.score))
    }
}
