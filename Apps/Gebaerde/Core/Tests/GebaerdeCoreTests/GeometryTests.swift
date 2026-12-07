import XCTest
@testable import GebaerdeCore

/// Eigenschaften der Geometrie, unabhängig vom Python-Spiegel geprüft.
final class GeometryTests: XCTestCase {
    var lib: TemplateLibrary!
    var fx: Fixtures!

    override func setUpWithError() throws {
        lib = try TemplateLibrary.bundled()
        fx = try Fixtures.load()
    }

    private func hand(_ alpha: String, _ letter: String, variant: Int = 0) throws -> HandObservation {
        let h = try XCTUnwrap(fx.hands.first { $0.alphabet == alpha && $0.letter == letter && $0.variant == variant })
        return HandObservation(xy: h.points)
    }

    private func transformed(_ h: HandObservation, scale: Double, angleDeg: Double, shift: Vec2) -> HandObservation {
        let a: Double = angleDeg * .pi / 180
        let c: Double = cos(a), s: Double = sin(a)
        return HandObservation(points: h.points.map { (p: Vec2) -> Vec2 in
            let x: Double = (p.x * c - p.y * s) * scale + shift.x
            let y: Double = (p.x * s + p.y * c) * scale + shift.y
            return Vec2(x, y)
        })
    }

    func testMirrorScaleShiftInvariance() throws {
        for letter in ["A", "B", "F", "K", "R", "W", "Y"] {
            let h = try hand("asl", letter)
            let a = try XCTUnwrap(FeatureExtractor.features(h))
            let b = try XCTUnwrap(FeatureExtractor.features(transformed(h.mirrored(), scale: 3.7, angleDeg: 0,
                                                                         shift: Vec2(-120, 940))))
            for f in Feature.allCases {
                XCTAssertEqual(a[f], b[f], accuracy: 1e-9, "\(letter) \(f.rawValue)")
            }
        }
    }

    func testInPlaneRotationOnlyChangesOrientation() throws {
        let h = try hand("dgs", "V")
        let a = try XCTUnwrap(FeatureExtractor.features(h))
        let b = try XCTUnwrap(FeatureExtractor.features(transformed(h, scale: 1, angleDeg: 90, shift: .zero)))
        for f in Feature.allCases where f != .orient {
            XCTAssertEqual(a[f], b[f], accuracy: 1e-9, f.rawValue)
        }
        XCTAssertEqual(b[.orient], 0.5, accuracy: 0.05, "Hand zur Seite = 90°")
    }

    func testOrientationSeparatesUpFromDown() throws {
        let g = try XCTUnwrap(FeatureExtractor.features(try hand("asl", "G")))
        let q = try XCTUnwrap(FeatureExtractor.features(try hand("asl", "Q")))
        XCTAssertLessThan(g[.orient], 0.6)
        XCTAssertGreaterThan(q[.orient], 0.85)
    }

    func testCurlSeparatesStraightFromFist() throws {
        let b = try XCTUnwrap(FeatureExtractor.features(try hand("asl", "B")))
        let s = try XCTUnwrap(FeatureExtractor.features(try hand("asl", "S")))
        for fin in Finger.allCases {
            XCTAssertLessThan(b[Feature.curl(fin)], 0.2, "B \(fin)")
            XCTAssertGreaterThan(s[Feature.curl(fin)], 0.8, "S \(fin)")
        }
    }

    func testCrossingOnlyForR() throws {
        let r = try XCTUnwrap(FeatureExtractor.features(try hand("asl", "R")))
        let u = try XCTUnwrap(FeatureExtractor.features(try hand("asl", "U")))
        let v = try XCTUnwrap(FeatureExtractor.features(try hand("asl", "V")))
        XCTAssertGreaterThan(r[.crossIM], 0.08)
        XCTAssertEqual(u[.crossIM], 0, accuracy: 1e-9)
        XCTAssertEqual(v[.crossIM], 0, accuracy: 1e-9)
    }

    func testCalibrationFromFlatHandZeroesCurl() throws {
        let b = try hand("asl", "B")
        let cal = Calibration.fromFlatHand(b)
        let f = try XCTUnwrap(FeatureExtractor.features(b, calibration: cal))
        for fin in Finger.allCases {
            XCTAssertEqual(f[Feature.curl(fin)], 0, accuracy: 1e-9)
        }
    }

    func testDegenerateHandIsRejected() {
        let h = HandObservation(points: Array(repeating: Vec2(5, 5), count: 21))
        XCTAssertNil(FeatureExtractor.features(h))
    }

    func testLowConfidenceIsNotReliable() throws {
        let h = try hand("asl", "L")
        var conf = Array(repeating: 0.9, count: 21)
        conf[Joint.thumbTip.rawValue] = 0.1
        let low = HandObservation(points: h.points, confidences: conf)
        XCTAssertFalse(low.isReliable())
        let coach = Coach(library: lib, alphabet: .asl)
        XCTAssertEqual(coach.check(low, target: "L").state, .noReliableHand)
    }
}
