import CoreMotion
import Foundation
import Observation

/// Stativ-Hinweis: misst die Drehrate des Geräts und meldet „ruhig“, wenn sie eine Sekunde lang klein bleibt.
/// Ohne Bewegungssensor (Simulator) bleibt der Zustand unbekannt.
@MainActor
@Observable
final class SteadyMeter {
    enum Reading: Equatable { case unknown, moving, steady }

    private(set) var reading = Reading.unknown
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var calmSince: Date?
    @ObservationIgnored private var smoothed: Double = 1

    /// Schwelle in rad/s; ein Stativ oder eine feste Auflage bleibt deutlich darunter.
    static let calmLimit = 0.035

    func begin() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 20
        motion.startDeviceMotionUpdates(to: .main) { [weak self] sample, _ in
            guard let self, let rate = sample?.rotationRate else { return }
            let size = (rate.x * rate.x + rate.y * rate.y + rate.z * rate.z).squareRoot()
            self.take(size, at: Date())
        }
    }

    func end() {
        motion.stopDeviceMotionUpdates()
        reading = .unknown
        calmSince = nil
    }

    /// Glättet die Drehrate und entscheidet (auch für Tests aufrufbar).
    func take(_ rate: Double, at moment: Date) {
        smoothed = smoothed * 0.8 + rate * 0.2
        if smoothed < Self.calmLimit {
            if calmSince == nil { calmSince = moment }
            if let since = calmSince, moment.timeIntervalSince(since) >= 1 { reading = .steady }
        } else {
            calmSince = nil
            reading = .moving
        }
    }
}
