import Foundation

/// Die 21 Handpunkte in der Reihenfolge von `VNHumanHandPoseObservation.JointName`.
public enum Joint: Int, CaseIterable, Sendable {
    case wrist = 0
    case thumbCMC, thumbMP, thumbIP, thumbTip
    case indexMCP, indexPIP, indexDIP, indexTip
    case middleMCP, middlePIP, middleDIP, middleTip
    case ringMCP, ringPIP, ringDIP, ringTip
    case littleMCP, littlePIP, littleDIP, littleTip

    /// Name wie in handshapes.json ("indexTip", "middleMCP" …).
    public var name: String { String(describing: self) }

    public init?(name: String) {
        guard let j = Joint.allCases.first(where: { $0.name == name }) else { return nil }
        self = j
    }
}

/// Die vier Langfinger; der Daumen wird über seine Spitzenlage beschrieben.
public enum Finger: String, CaseIterable, Sendable {
    case index, middle, ring, little

    public var mcp: Joint {
        switch self {
        case .index: return .indexMCP
        case .middle: return .middleMCP
        case .ring: return .ringMCP
        case .little: return .littleMCP
        }
    }

    public var tip: Joint {
        switch self {
        case .index: return .indexTip
        case .middle: return .middleTip
        case .ring: return .ringTip
        case .little: return .littleTip
        }
    }
}

/// 2D-Punkt in Bildkoordinaten mit y nach oben (wie Vision), in Pixeln oder beliebiger Einheit.
public struct Vec2: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Vec2(0, 0)

    public static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x + b.x, a.y + b.y) }
    public static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x - b.x, a.y - b.y) }
    public static func * (a: Vec2, s: Double) -> Vec2 { Vec2(a.x * s, a.y * s) }
    public static func / (a: Vec2, s: Double) -> Vec2 { Vec2(a.x / s, a.y / s) }

    public func dot(_ o: Vec2) -> Double { x * o.x + y * o.y }
    public var length: Double { hypot(x, y) }

    public var unit: Vec2 {
        let n = length
        return n > 1e-12 ? self / n : .zero
    }
}

/// Händigkeit laut Erkennung. Die Merkmale sind spiegelinvariant und brauchen sie nicht;
/// sie dient nur der Anzeige ("rechte Hand erkannt").
public enum Handedness: String, Sendable {
    case left, right, unknown
}

/// Eine erkannte Hand: 21 Punkte (Reihenfolge `Joint`), optional mit Konfidenz je Punkt.
public struct HandObservation: Sendable {
    public var points: [Vec2]
    public var confidences: [Double]?
    public var handedness: Handedness

    public init(points: [Vec2], confidences: [Double]? = nil, handedness: Handedness = .unknown) {
        precondition(points.count == Joint.allCases.count, "Es werden genau 21 Handpunkte erwartet")
        if let c = confidences {
            precondition(c.count == points.count, "Konfidenz je Punkt erwartet")
        }
        self.points = points
        self.confidences = confidences
        self.handedness = handedness
    }

    public subscript(_ j: Joint) -> Vec2 { points[j.rawValue] }

    /// Bequemer Aufbau aus [[x, y]] (Fixtures, Python-Spiegel).
    public init(xy: [[Double]]) {
        self.init(points: xy.map { Vec2($0[0], $0[1]) })
    }

    /// Alle Punkte sicher genug erkannt? Ohne Konfidenzen gilt die Hand als vollständig.
    public func isReliable(minConfidence: Double = GeometryConstants.minConfidence) -> Bool {
        guard let c = confidences else { return true }
        return c.allSatisfy { $0 >= minConfidence }
    }

    /// Spiegelbild (x -> -x), z. B. für Tests und die Linkshänder-Ansicht.
    public func mirrored() -> HandObservation {
        HandObservation(points: points.map { Vec2(-$0.x, $0.y) }, confidences: confidences,
                        handedness: handedness == .left ? .right : (handedness == .right ? .left : .unknown))
    }
}
