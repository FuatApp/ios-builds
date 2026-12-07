#if canImport(Vision)
import CoreGraphics
import Vision

extension Joint {
    /// Zuordnung zu den Punktnamen von Vision.
    public var visionName: VNHumanHandPoseObservation.JointName {
        switch self {
        case .wrist: return .wrist
        case .thumbCMC: return .thumbCMC
        case .thumbMP: return .thumbMP
        case .thumbIP: return .thumbIP
        case .thumbTip: return .thumbTip
        case .indexMCP: return .indexMCP
        case .indexPIP: return .indexPIP
        case .indexDIP: return .indexDIP
        case .indexTip: return .indexTip
        case .middleMCP: return .middleMCP
        case .middlePIP: return .middlePIP
        case .middleDIP: return .middleDIP
        case .middleTip: return .middleTip
        case .ringMCP: return .ringMCP
        case .ringPIP: return .ringPIP
        case .ringDIP: return .ringDIP
        case .ringTip: return .ringTip
        case .littleMCP: return .littleMCP
        case .littlePIP: return .littlePIP
        case .littleDIP: return .littleDIP
        case .littleTip: return .littleTip
        }
    }
}

extension HandObservation {
    /// Übernimmt eine Vision-Beobachtung. Vision liefert normierte Koordinaten (0…1, Ursprung
    /// unten links) getrennt je Achse; ohne Umrechnung auf Pixel wären Winkel und Abstände bei
    /// nicht quadratischen Bildern verzerrt. Deshalb wird hier mit der Bildgröße skaliert.
    /// Alles läuft auf dem Gerät; es wird kein Bild gespeichert oder versendet.
    public init(_ observation: VNHumanHandPoseObservation, imageSize: CGSize) throws {
        var pts: [Vec2] = []
        var conf: [Double] = []
        for j in Joint.allCases {
            let p = try observation.recognizedPoint(j.visionName)
            pts.append(Vec2(Double(p.location.x * imageSize.width), Double(p.location.y * imageSize.height)))
            conf.append(Double(p.confidence))
        }
        let hand: Handedness
        switch observation.chirality {
        case .left: hand = .left
        case .right: hand = .right
        default: hand = .unknown
        }
        self.init(points: pts, confidences: conf, handedness: hand)
    }
}
#endif
