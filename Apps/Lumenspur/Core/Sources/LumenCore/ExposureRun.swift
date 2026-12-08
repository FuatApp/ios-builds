import CoreGraphics
import Foundation

/// Zwischenstand einer laufenden Belichtung.
public struct RunPulse: Sendable {
    public let frames: Int
    /// Belichtete Zeit in Sekunden (Zeitstempel der Quelle, ab dem ersten Bild).
    public let seconds: Double
}

/// Wie eine Belichtung endete.
public enum RunEnding: Equatable, Sendable {
    case sourceFinished
    case reachedLimit
    case stopped
}

public struct RunReport: Equatable, Sendable {
    public let frames: Int
    public let seconds: Double
    public let ending: RunEnding

    public init(frames: Int, seconds: Double, ending: RunEnding) {
        self.frames = frames
        self.seconds = seconds
        self.ending = ending
    }
}

/// Treibt eine Quelle durch einen Stapel. Jedes Bild wird in einem eigenen Autorelease-Bereich
/// verarbeitet und sofort losgelassen; so bleibt der Speicher über beliebig viele Bilder gleich.
public final class ExposureRun {
    public let intake: LightIntake
    public let plate: ExposurePlate
    private var startStamp: Double?

    public init(intake: LightIntake, plate: ExposurePlate) {
        self.intake = intake
        self.plate = plate
    }

    /// Größe des Stapels für eine Quelle: aufrecht, längste Kante höchstens `longEdge`.
    public static func plateSize(for intake: LightIntake, longEdge: Int) -> PlateSize {
        intake.turn.upright(width: intake.rawSize.width, height: intake.rawSize.height).fitted(longEdge: longEdge)
    }

    /// Läuft bis zum Ende der Quelle, bis `limit` Sekunden belichtet sind oder `shouldStop` wahr wird.
    /// `pulse` kommt nach jedem Bild (auf dem aufrufenden Thread).
    public func drain(limit: Double? = nil, shouldStop: () -> Bool = { false },
                      pulse: (RunPulse) -> Void = { _ in }) throws -> RunReport {
        var frames = 0
        var seconds = 0.0
        while true {
            if shouldStop() { return RunReport(frames: frames, seconds: seconds, ending: .stopped) }
            var finished = false
            var problem: Error?
            autoreleasepool {
                do {
                    guard let frame = try intake.pull() else { finished = true; return }
                    let origin = startStamp ?? frame.seconds
                    startStamp = origin
                    try plate.absorb(frame.pixels, turn: intake.turn)
                    frames += 1
                    // Dauer = Abstand zum ersten Bild plus ein Bildintervall.
                    seconds = max(frame.seconds - origin, 0) + 1 / max(intake.framesPerSecond, 1)
                } catch {
                    problem = error
                }
            }
            if let problem { throw problem }
            if finished { return RunReport(frames: frames, seconds: seconds, ending: .sourceFinished) }
            pulse(RunPulse(frames: frames, seconds: seconds))
            if let limit, seconds >= limit - 1e-6 {
                return RunReport(frames: frames, seconds: seconds, ending: .reachedLimit)
            }
        }
    }
}

/// Speicherverbrauch des Prozesses (phys_footprint), für die Konstanz-Tests und die Diagnose.
public enum FootprintGauge {
    public static func bytes() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? UInt64(info.phys_footprint) : 0
    }
}
