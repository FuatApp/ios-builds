import LumenCore
import XCTest

/// Videodatei mit 10.000 Bildern (64×64, 5:33 min) durch die echte Pipeline: Ergebnis gegen die numpy-
/// Referenz aus denselben dekodierten Bildern, Speicher über die ganze Länge konstant.
final class ReelEnduranceTests: XCTestCase {
    override func setUp() {
        executionTimeAllowance = 240
    }

    private func runDrift(law: BlendLaw, footprints: inout [UInt64]) async throws -> (ExposurePlate, RunReport) {
        let intake = try await ReelIntake.open(try FixtureShelf.url("drift", "mp4"))
        XCTAssertEqual(intake.rawSize, PlateSize(width: 64, height: 64))
        let plate = PlateFoundry.make(law: law, size: ExposureRun.plateSize(for: intake, longEdge: 1920))
        XCTAssertTrue(plate is MetalPlate, "GPU-Stapel erwartet")
        var samples: [UInt64] = []
        let report = try ExposureRun(intake: intake, plate: plate).drain { pulse in
            if pulse.frames % 500 == 0 { samples.append(FootprintGauge.bytes()) }
        }
        footprints = samples
        return (plate, report)
    }

    func testTenThousandFramesBrightestMatchesReferenceAndMemoryStaysFlat() async throws {
        var footprints: [UInt64] = []
        let (plate, report) = try await runDrift(law: .brightest, footprints: &footprints)
        XCTAssertEqual(report.frames, 10_000)
        XCTAssertEqual(report.ending, .sourceFinished)
        XCTAssertEqual(report.seconds, 10_000.0 / 30, accuracy: 0.1)

        let reference = try FixtureShelf.reference("drift_reference")
        let gap = deviation(try plate.linearRGB(), try FixtureShelf.floats(reference, "brightest"))
        // Video: H.264 dekodiert bitgleich, nur die YUV→RGB-Umrechnung kann um Rundungsstufen abweichen.
        XCTAssertLessThanOrEqual(gap.max, 3.0 / 255, "größte Abweichung \(gap.max * 255)/255")
        XCTAssertLessThan(gap.mean, 1.0 / 255, "mittlere Abweichung \(gap.mean * 255)/255")

        // Speicher: ab Bild 1.000 darf er nicht weiter wachsen (keine Bildliste, keine Lecks).
        XCTAssertGreaterThanOrEqual(footprints.count, 19)
        let settled = footprints[1]
        let peak = footprints.max() ?? 0
        let growth = Int64(peak) - Int64(settled)
        print("Speicher Bild 1.000: \(settled / 1_048_576) MB, Spitze: \(peak / 1_048_576) MB, Zuwachs \(growth / 1024) KB")
        XCTAssertLessThan(growth, 12 * 1_048_576, "Speicher wächst über die Belichtung: \(growth / 1024) KB")
    }

    func testTenThousandFramesMeanMatchesReference() async throws {
        var footprints: [UInt64] = []
        let (plate, report) = try await runDrift(law: .mean, footprints: &footprints)
        XCTAssertEqual(report.frames, 10_000)
        let reference = try FixtureShelf.reference("drift_reference")
        let gap = deviation(try plate.linearRGB(), try FixtureShelf.floats(reference, "mean"))
        XCTAssertLessThanOrEqual(gap.max, 2.0 / 255, "größte Abweichung \(gap.max * 255)/255")
        let growth = Int64(footprints.max() ?? 0) - Int64(footprints[1])
        XCTAssertLessThan(growth, 12 * 1_048_576)
    }

    func testLimitStopsAtFifteenSeconds() async throws {
        let intake = try await ReelIntake.open(try FixtureShelf.url("drift", "mp4"))
        let plate = PlateFoundry.make(law: .brightest, size: PlateSize(width: 64, height: 64))
        let report = try ExposureRun(intake: intake, plate: plate).drain(limit: 15)
        XCTAssertEqual(report.ending, .reachedLimit)
        XCTAssertEqual(report.frames, 450)
        XCTAssertGreaterThanOrEqual(report.seconds, 15)
    }

    func testStopFlagEndsRun() async throws {
        let intake = try await ReelIntake.open(try FixtureShelf.url("drift", "mp4"))
        let plate = PlateFoundry.make(law: .mean, size: PlateSize(width: 64, height: 64))
        var seen = 0
        let report = try ExposureRun(intake: intake, plate: plate).drain(shouldStop: { seen >= 100 }) { _ in seen += 1 }
        XCTAssertEqual(report.ending, .stopped)
        XCTAssertEqual(report.frames, 100)
        intake.cancel()
    }
}
