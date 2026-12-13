import AVFoundation
import LumenCore
import UIKit

/// Wie Aufnahme und Anzeige gedreht werden, damit das Foto aufrecht ist (reine Rechnung, getestet).
/// Winkel in Grad im Uhrzeigersinn, wie AVFoundation sie meldet: 90 = Gerät aufrecht gehalten.
struct LevelAngles: Equatable {
    /// Dreht das Sensorbild so, dass der Horizont im Foto waagerecht liegt (folgt der Schwerkraft).
    var photo: Double
    /// Dreht das Sensorbild so, dass es im Sucher zur Wirklichkeit passt (folgt zusätzlich der Oberfläche).
    var screen: Double

    static let upright = LevelAngles(photo: 90, screen: 90)

    private static func quarters(_ degrees: Double) -> Int {
        guard degrees.isFinite else { return 0 }
        return ((Int((degrees / 90).rounded()) % 4) + 4) % 4
    }

    /// Drehung des Stapels. `delivered` = Winkel, den die Kameraverbindung schon selbst angewendet hat.
    func plateTurn(delivered: Double) -> QuarterTurn {
        QuarterTurn(rawValue: UInt32(Self.quarters(photo - delivered))) ?? QuarterTurn.none
    }

    /// Wie das (schon aufrechte) wachsende Foto im Sucher liegen muss. Auf dem iPhone bleibt die Oberfläche
    /// hochkant, auch wenn es quer auf dem Stativ steht: dann liegt das Foto im Sucher quer, genau wie die Vorschau.
    /// `exposed` = Winkel beim Start der Belichtung; die Oberfläche darf sich danach noch drehen.
    static func liveOrientation(screen: Double, exposed: Double) -> UIImage.Orientation {
        switch quarters(screen - exposed) {
        case 1: return .right
        case 2: return .down
        case 3: return .left
        default: return .up
        }
    }
}

/// Beobachtet die Lage des Geräts (AVCaptureDevice.RotationCoordinator) und dreht die Vorschau mit.
/// Die laufende Belichtung bleibt davon unberührt: Sie merkt sich den Winkel vom Start.
@MainActor
final class LevelGuide {
    private let coordinator: AVCaptureDevice.RotationCoordinator
    private weak var glass: AVCaptureVideoPreviewLayer?
    private var watch: NSKeyValueObservation?

    init(camera: AVCaptureDevice, glass: AVCaptureVideoPreviewLayer) {
        coordinator = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: glass)
        self.glass = glass
        watch = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.align() }
        }
        align()
    }

    var angles: LevelAngles {
        LevelAngles(photo: Double(coordinator.videoRotationAngleForHorizonLevelCapture),
                    screen: Double(coordinator.videoRotationAngleForHorizonLevelPreview))
    }

    func align() {
        let angle = coordinator.videoRotationAngleForHorizonLevelPreview
        guard let link = glass?.connection, link.isVideoRotationAngleSupported(angle) else { return }
        link.videoRotationAngle = angle
    }
}
