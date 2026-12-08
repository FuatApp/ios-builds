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

        assertFlat(footprints)
    }

    /// Speicher ist konstant, wenn er nach dem Einschwingen (ab Bild 1.000) um weniger als 8 MB über seinen
    /// Tiefstwert steigt. Ein Leck von nur 1 KB je Bild ergäbe über 9.000 Bilder ≥ 9 MB; Allokator-Stufen
    /// (Seiten von ~1 MB) bleiben darunter. Die Steigung der zweiten Hälfte wird zur Diagnose mit ausgegeben.
    private func assertFlat(_ samples: [UInt64], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertGreaterThanOrEqual(samples.count, 19, file: file, line: line)
        let mb = samples.map { Double($0) / 1_048_576 }
        print("Speicher je 500 Bilder (MB): " + mb.map { String(format: "%.1f", $0) }.joined(separator: " "))
        let tail = Array(mb.suffix(10))
        let xs = (0 ..< tail.count).map { Double($0) * 0.5 } // in 1.000 Bildern
        let mx = xs.reduce(0, +) / Double(xs.count)
        let my = tail.reduce(0, +) / Double(tail.count)
        var covariance = 0.0
        var spread = 0.0
        for (x, y) in zip(xs, tail) {
            covariance += (x - mx) * (y - my)
            spread += (x - mx) * (x - mx)
        }
        let slope = covariance / spread
        print(String(format: "Steigung zweite Hälfte: %.3f MB je 1.000 Bilder", slope))
        let settled = mb.dropFirst(2).min() ?? 0
        let late = mb.suffix(5).max() ?? 0
        print(String(format: "Zuwachs nach dem Einschwingen: %.1f MB", late - settled))
        XCTAssertLessThan(late - settled, 8, "Speicher wächst: \(late - settled) MB (Steigung \(slope) MB/1.000)",
                          file: file, line: line)
    }

    func testTenThousandFramesMeanMatchesReference() async throws {
        var footprints: [UInt64] = []
        let (plate, report) = try await runDrift(law: .mean, footprints: &footprints)
        XCTAssertEqual(report.frames, 10_000)
        let reference = try FixtureShelf.reference("drift_reference")
        let gap = deviation(try plate.linearRGB(), try FixtureShelf.floats(reference, "mean"))
        XCTAssertLessThanOrEqual(gap.max, 2.0 / 255, "größte Abweichung \(gap.max * 255)/255")
        assertFlat(footprints)
    }

    func testLimitStopsAtFifteenSeconds() async throws {
        let intake = try await ReelIntake.open(try FixtureShelf.url("drift", "mp4"))
        let plate = PlateFoundry.make(law: .brightest, size: PlateSize(width: 64, height: 64))
        let report = try ExposureRun(intake: intake, plate: plate).drain(limit: 15)
        XCTAssertEqual(report.ending, .reachedLimit)
        XCTAssertEqual(report.frames, 450)
        XCTAssertGreaterThanOrEqual(report.seconds, 15 - 1e-6)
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
