import Foundation

/// Feste Größen der Geometrie. Müssen mit tools/gebaerde_geometry.py und dem Block
/// "constants" in handshapes.json übereinstimmen (geprüft in LibraryTests).
public enum GeometryConstants {
    /// Abstand Fingerspitze–Handgelenk geteilt durch MCP–Handgelenk bei gestrecktem Finger.
    public static let rStraight: [Finger: Double] = [.index: 1.74, .middle: 1.80, .ring: 1.78, .little: 1.65]
    /// Derselbe Quotient bei voller Faust.
    public static let rFist = 0.72
    /// Unterhalb dieser Handflächenbreite (relativ zur Länge) gilt die Hand als Seitenansicht.
    public static let minWidth = 0.2
    public static let spreadNormDeg = 45.0
    public static let minConfidence = 0.3
    public static let passScore = 0.75
    public static let passMaxZ = 2.0
    public static let zCap = 4.0
    public static let motionTol = 0.35
}

/// Die 14 Merkmale einer Handform. Reihenfolge = Reihenfolge im Python-Spiegel.
public enum Feature: String, CaseIterable, Sendable {
    case curlIndex = "curl_index"
    case curlMiddle = "curl_middle"
    case curlRing = "curl_ring"
    case curlLittle = "curl_little"
    case thumbLat = "thumb_lat"
    case thumbH = "thumb_h"
    case spreadIM = "spread_im"
    case spreadMR = "spread_mr"
    case spreadRL = "spread_rl"
    case crossIM = "cross_im"
    case tipTI = "tip_ti"
    case tipTM = "tip_tm"
    case orient = "orient"
    case palmWidth = "palm_width"

    public static func curl(_ f: Finger) -> Feature {
        switch f {
        case .index: return .curlIndex
        case .middle: return .curlMiddle
        case .ring: return .curlRing
        case .little: return .curlLittle
        }
    }

    var order: Int { Feature.allCases.firstIndex(of: self)! }
}

public struct FeatureVector: Sendable, Equatable {
    public private(set) var values: [Double]

    public init() { values = Array(repeating: 0, count: Feature.allCases.count) }

    public subscript(_ f: Feature) -> Double {
        get { values[f.order] }
        set { values[f.order] = newValue }
    }
}

/// Persönliche Fingerlängen aus einer flachen Hand (ersetzt `rStraight`).
public struct Calibration: Sendable, Equatable {
    public var rStraight: [Finger: Double]

    public init(rStraight: [Finger: Double]) { self.rStraight = rStraight }

    /// Flache Hand mit geschlossenen, gestreckten Fingern zur Kamera halten.
    public static func fromFlatHand(_ hand: HandObservation) -> Calibration {
        let w = hand[.wrist]
        var r: [Finger: Double] = [:]
        for f in Finger.allCases {
            let mcp = (hand[f.mcp] - w).length
            r[f] = (hand[f.tip] - w).length / max(mcp, 1e-12)
        }
        return Calibration(rStraight: r)
    }
}

/// Handrahmen: u = Handachse (Handgelenk -> Mittelfinger-MCP), v = Querachse Richtung kleiner Finger.
/// Weil v aus den eigenen Handpunkten entsteht, sind alle Merkmale spiegel-, skalierungs- und
/// verschiebungsinvariant, also unabhängig von linker/rechter Hand und Frontkamera-Spiegelung.
public struct HandFrame: Sendable {
    public let u: Vec2
    public let v: Vec2
    public let palmLength: Double
    /// Sichtbare Handflächenbreite relativ zur Handflächenlänge (frontal ≈ 0,6, seitlich klein).
    public let width: Double

    public init?(_ hand: HandObservation) {
        let axis = hand[.middleMCP] - hand[.wrist]
        let palm = axis.length
        guard palm > 1e-9 else { return nil }
        let u = axis.unit
        let vraw = hand[.littleMCP] - hand[.indexMCP]
        var v = vraw - u * vraw.dot(u)
        let width = v.length / palm
        if width < GeometryConstants.minWidth {
            let perp = Vec2(-u.y, u.x)
            let s: Double = vraw.dot(perp) >= 0 ? 1 : -1
            v = perp * s
        } else {
            v = v.unit
        }
        self.u = u
        self.v = v
        self.palmLength = palm
        self.width = width
    }
}

public enum FeatureExtractor {
    /// Merkmale einer Hand; nil, wenn die Hand entartet ist (Handgelenk = Mittelfinger-MCP).
    public static func features(_ hand: HandObservation, calibration: Calibration? = nil) -> FeatureVector? {
        guard let frame = HandFrame(hand) else { return nil }
        let w = hand[.wrist]
        let palm = frame.palmLength
        var f = FeatureVector()

        for fin in Finger.allCases {
            let rs = calibration?.rStraight[fin] ?? GeometryConstants.rStraight[fin]!
            let mcpDist = max((hand[fin.mcp] - w).length, 1e-12)
            let r = (hand[fin.tip] - w).length / mcpDist
            let curl = (rs - r) / (rs - GeometryConstants.rFist)
            f[Feature.curl(fin)] = min(1, max(0, curl))
        }

        let tt = hand[.thumbTip]
        f[.thumbLat] = (tt - hand[.indexMCP]).dot(frame.v) / palm
        f[.thumbH] = (tt - w).dot(frame.u) / palm

        func dir(_ fin: Finger) -> Vec2 { hand[fin.tip] - hand[fin.mcp] }
        f[.spreadIM] = angleDeg(dir(.index), dir(.middle)) / GeometryConstants.spreadNormDeg
        f[.spreadMR] = angleDeg(dir(.middle), dir(.ring)) / GeometryConstants.spreadNormDeg
        f[.spreadRL] = angleDeg(dir(.ring), dir(.little)) / GeometryConstants.spreadNormDeg

        let lateral = (hand[.middleTip] - hand[.indexTip]).dot(frame.v) / palm
        f[.crossIM] = max(0, -lateral)

        f[.tipTI] = (tt - hand[.indexTip]).length / palm
        f[.tipTM] = (tt - hand[.middleTip]).length / palm
        f[.orient] = acos(min(1, max(-1, frame.u.y))) * 180 / .pi / 180
        f[.palmWidth] = frame.width
        return f
    }

    static func angleDeg(_ a: Vec2, _ b: Vec2) -> Double {
        let na = a.length, nb = b.length
        guard na > 1e-12, nb > 1e-12 else { return 0 }
        let c = min(1, max(-1, a.dot(b) / (na * nb)))
        return acos(c) * 180 / .pi
    }
}
