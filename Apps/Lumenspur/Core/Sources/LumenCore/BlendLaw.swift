import CoreGraphics
import Foundation

/// Wie neue Bilder in die Belichtung eingehen. Werte liegen je Kanal zwischen 0 und 1.
public enum BlendLaw: Equatable, Sendable {
    /// Hellster Wert je Kanal gewinnt (Lichtmalerei, Lichtspuren).
    case brightest
    /// Laufender Mittelwert (seidiges Wasser): `acc += (x - acc) / n`.
    case mean
    /// Hellster Wert, ältere Spuren verglühen um `keep` je Bild (Feuerwerk, Wunderkerze).
    case ember(keep: Float)
    /// Hellster Wert, das letzte Bild liegt scharf obenauf (Blitz am Ende).
    case rearCurtain

    /// Kennzahl für den Metal-Kernel.
    var kernelCode: UInt32 {
        switch self {
        case .brightest: return 0
        case .mean: return 1
        case .ember: return 2
        case .rearCurtain: return 3
        }
    }

    var keepFactor: Float {
        if case .ember(let keep) = self { return keep }
        return 1
    }

    /// Verglühen je Bild aus einer Halbwertszeit in Sekunden und der Bildrate.
    public static func ember(halfLife seconds: Double, framesPerSecond: Double) -> BlendLaw {
        let frames = max(seconds * max(framesPerSecond, 1), 1)
        return .ember(keep: Float(pow(0.5, 1 / frames)))
    }
}

/// Pixelmaße des Stapels (aufrecht, nach Drehung und Skalierung).
public struct PlateSize: Equatable, Sendable {
    public var width: Int
    public var height: Int

    public init(width: Int, height: Int) {
        self.width = max(width, 1)
        self.height = max(height, 1)
    }

    public var pixelCount: Int { width * height }

    /// Verkleinert proportional, bis die längere Kante höchstens `edge` misst; nie vergrößern.
    public func fitted(longEdge edge: Int) -> PlateSize {
        let long = max(width, height)
        guard edge > 0, long > edge else { return self }
        let factor = Double(edge) / Double(long)
        return PlateSize(width: Int((Double(width) * factor).rounded()),
                         height: Int((Double(height) * factor).rounded()))
    }
}

/// Vierteldrehung im Uhrzeigersinn, mit der ein Quellbild aufrecht steht (Videos vom iPhone).
public enum QuarterTurn: UInt32, Sendable {
    case none = 0, clockwise = 1, half = 2, counterClockwise = 3

    /// Liest die Drehung aus der `preferredTransform` einer Videospur.
    public init(transform t: CGAffineTransform) {
        let degrees = (atan2(Double(t.b), Double(t.a)) * 180 / .pi).rounded()
        switch Int(degrees) {
        case 90: self = .clockwise
        case 180, -180: self = .half
        case -90: self = .counterClockwise
        default: self = .none
        }
    }

    /// Aufrechte Maße zu einer Quelle mit `width`×`height`.
    public func upright(width: Int, height: Int) -> PlateSize {
        switch self {
        case .clockwise, .counterClockwise: return PlateSize(width: height, height: width)
        default: return PlateSize(width: width, height: height)
        }
    }

    /// Ordnet einem aufrechten Punkt (normiert 0..1) die Stelle im Quellbild zu.
    func sourcePoint(u: Double, v: Double) -> (Double, Double) {
        switch self {
        case .none: return (u, v)
        case .clockwise: return (v, 1 - u)
        case .half: return (1 - u, 1 - v)
        case .counterClockwise: return (1 - v, u)
        }
    }
}

/// Entwicklung: Schwarzpunkt abziehen, dann die Helligkeit der Spur verstärken.
public struct DevelopCurve: Equatable, Sendable {
    /// Verstärkung der Spur (0,25 … 4).
    public var gain: Float
    /// Schwarzpunkt (0 … 0,5): alles darunter wird schwarz.
    public var blackPoint: Float

    public init(gain: Float = 1, blackPoint: Float = 0) {
        self.gain = min(max(gain, 0.25), 4)
        self.blackPoint = min(max(blackPoint, 0), 0.5)
    }

    public static let neutral = DevelopCurve()

    public func apply(_ value: Float) -> Float {
        let lifted = (value - blackPoint) / max(1 - blackPoint, 0.0001)
        return min(max(lifted * gain, 0), 1)
    }
}

/// Fügt Spur und letztes Bild für den Blitz-am-Ende-Modus zusammen (Screen-Überlagerung).
@inline(__always)
func curtainBlend(trail: Float, last: Float) -> Float {
    let streak = max(trail - last, 0)
    return 1 - (1 - last) * (1 - streak)
}
