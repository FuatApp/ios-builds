import CoreVideo
import LumenCore
import Metal
import XCTest

/// Findet die Testdaten im Test-Bundle (Tests/Fixtures, erzeugt mit tools/lumenspur_media.py fixtures).
final class FixtureShelf {
    static var bundle: Bundle { Bundle(for: FixtureShelf.self) }

    static func url(_ name: String, _ ext: String) throws -> URL {
        try XCTUnwrap(bundle.url(forResource: name, withExtension: ext), "Fixture \(name).\(ext) fehlt")
    }

    static func reference(_ name: String) throws -> [String: Any] {
        let data = try Data(contentsOf: url(name, "json"))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    static func floats(_ table: [String: Any], _ key: String) throws -> [Float] {
        let raw = try XCTUnwrap(table[key] as? [NSNumber], "Referenz \(key) fehlt")
        return raw.map { $0.floatValue }
    }

    static func sequence() throws -> [URL] {
        try (0 ..< 12).map { try url(String(format: "seq_%02d", $0), "png") }
    }
}

/// Größte und mittlere Abweichung zweier gleich langer Wertereihen.
func deviation(_ a: [Float], _ b: [Float]) -> (max: Float, mean: Float) {
    precondition(a.count == b.count)
    var worst: Float = 0
    var sum: Float = 0
    for i in a.indices {
        let d = abs(a[i] - b[i])
        worst = max(worst, d)
        sum += d
    }
    return (worst, sum / Float(max(a.count, 1)))
}

/// Belichtungsrechnung gegen numpy-Referenzen: Bildfolge (exakt) für GPU und CPU, alle vier Rechenregeln.
final class PipelineFixtureTests: XCTestCase {
    private let laws: [(String, BlendLaw)] = [("brightest", .brightest), ("mean", .mean),
                                              ("ember", .ember(keep: 0.9)), ("rearCurtain", .rearCurtain)]

    private func stacked(_ make: (BlendLaw, PlateSize) throws -> ExposurePlate, law: BlendLaw) throws -> [Float] {
        let intake = try StillRunIntake(files: FixtureShelf.sequence())
        let plate = try make(law, ExposureRun.plateSize(for: intake, longEdge: 4096))
        let report = try ExposureRun(intake: intake, plate: plate).drain()
        XCTAssertEqual(report.frames, 12)
        XCTAssertEqual(report.ending, .sourceFinished)
        return try plate.linearRGB()
    }

    func testSequenceMatchesNumpyOnGPU() throws {
        XCTAssertNotNil(MTLCreateSystemDefaultDevice(), "Metal muss im Simulator verfügbar sein")
        let reference = try FixtureShelf.reference("seq_reference")
        for (name, law) in laws {
            let ours = try stacked({ try MetalPlate(law: $0, size: $1) }, law: law)
            let theirs = try FixtureShelf.floats(reference, name)
            XCTAssertEqual(ours.count, theirs.count, name)
            let gap = deviation(ours, theirs)
            XCTAssertLessThan(gap.max, 1.0 / 255, "GPU \(name): größte Abweichung \(gap.max * 255)/255")
        }
    }

    func testSequenceMatchesNumpyOnCPU() throws {
        let reference = try FixtureShelf.reference("seq_reference")
        for (name, law) in laws {
            let ours = try stacked({ ArithmeticPlate(law: $0, size: $1) }, law: law)
            let gap = deviation(ours, try FixtureShelf.floats(reference, name))
            XCTAssertLessThan(gap.max, 1.0 / 255, "CPU \(name): größte Abweichung \(gap.max * 255)/255")
        }
    }

    func testDevelopRoundsLikeTheCurve() throws {
        let intake = try StillRunIntake(files: FixtureShelf.sequence())
        let plate = try MetalPlate(law: .brightest, size: ExposureRun.plateSize(for: intake, longEdge: 4096))
        _ = try ExposureRun(intake: intake, plate: plate).drain()
        let curve = DevelopCurve(gain: 1.6, blackPoint: 0.1)
        let image = try plate.develop(curve, longEdge: nil)
        XCTAssertEqual(image.width, 40)
        XCTAssertEqual(image.height, 30)
        let bytes = try XCTUnwrap(image.dataProvider?.data as Data?)
        let linear = try plate.linearRGB()
        for (pixel, channel) in [(0, 0), (37, 1), (500, 2), (1199, 0)] {
            let expected = UInt8((curve.apply(linear[pixel * 3 + channel]) * 255).rounded())
            let got = bytes[pixel * 4 + channel]
            XCTAssertLessThanOrEqual(abs(Int(got) - Int(expected)), 1, "Pixel \(pixel) Kanal \(channel)")
        }
        let preview = try plate.develop(.neutral, longEdge: 20)
        XCTAssertEqual(preview.width, 20)
        XCTAssertEqual(preview.height, 15)
    }

    func testGPUAndCPUAgreeWithRotation() throws {
        for turn in [QuarterTurn.clockwise, .half, .counterClockwise] {
            let files = try FixtureShelf.sequence()
            let size = turn.upright(width: 40, height: 30)
            let gpu = try MetalPlate(law: .brightest, size: size)
            let cpu = ArithmeticPlate(law: .brightest, size: size)
            for file in files {
                let image = try XCTUnwrap(StillEncoderBridge.load(file))
                let pixels = try PixelCrate.bgra(from: image)
                try gpu.absorb(pixels, turn: turn)
                try cpu.absorb(pixels, turn: turn)
            }
            let gap = deviation(try gpu.linearRGB(), try cpu.linearRGB())
            XCTAssertLessThan(gap.max, 1e-5, "Drehung \(turn)")
        }
    }

    func testClockwiseTurnPutsTopLeftAtTopRight() throws {
        // Ein Bild mit hellem Punkt oben links muss nach 90° im Uhrzeigersinn oben rechts liegen.
        let width = 4, height = 2
        var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &made)
        let buffer = try XCTUnwrap(made)
        CVPixelBufferLockBaseAddress(buffer, [])
        let base = try XCTUnwrap(CVPixelBufferGetBaseAddress(buffer)).assumingMemoryBound(to: UInt8.self)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        for y in 0 ..< height { for x in 0 ..< width { for c in 0 ..< 4 { base[y * stride + x * 4 + c] = 0 } } }
        base[0] = 255; base[1] = 255; base[2] = 255
        CVPixelBufferUnlockBaseAddress(buffer, [])
        let plate = ArithmeticPlate(law: .brightest, size: QuarterTurn.clockwise.upright(width: width, height: height))
        try plate.absorb(buffer, turn: .clockwise)
        let rgb = try plate.linearRGB()
        XCTAssertEqual(plate.size, PlateSize(width: 2, height: 4))
        XCTAssertEqual(rgb[(0 * 2 + 1) * 3], 1, "oben rechts hell")
        XCTAssertEqual(rgb[0], 0, "oben links dunkel")
    }
}

/// Kleiner Zugang zum Bild-Laden für die Tests.
enum StillEncoderBridge {
    static func load(_ url: URL) -> CGImage? { StillEncoder.load(url) }
}
