import XCTest
@testable import GebaerdeCore

/// Swift muss exakt dasselbe rechnen wie der Python-Spiegel (tools/gebaerde_geometry.py).
final class ParityTests: XCTestCase {
    var lib: TemplateLibrary!
    var fx: Fixtures!

    override func setUpWithError() throws {
        lib = try TemplateLibrary.bundled()
        fx = try Fixtures.load()
    }

    func testFeaturesMatchPython() throws {
        XCTAssertFalse(fx.hands.isEmpty)
        for h in fx.hands {
            let f = try XCTUnwrap(FeatureExtractor.features(HandObservation(xy: h.points)))
            for feature in Feature.allCases {
                let expected = try XCTUnwrap(h.features[feature.rawValue])
                XCTAssertEqual(f[feature], expected, accuracy: 1e-6,
                               "\(h.alphabet) \(h.letter) v\(h.variant) \(feature.rawValue)")
            }
        }
    }

    func testRankingAndScoreMatchPython() throws {
        for h in fx.hands {
            let a = alphabet(h.alphabet)
            let f = try XCTUnwrap(FeatureExtractor.features(HandObservation(xy: h.points)))
            let ranking = Matcher.rank(f, among: lib.staticLetters(a))
            XCTAssertEqual(ranking.first?.glyph, h.top1, "\(h.alphabet) \(h.letter) v\(h.variant)")
            let own = Matcher.score(f, try XCTUnwrap(lib.letter(h.letter, in: a)))
            XCTAssertEqual(own.score, h.own_score, accuracy: 1e-6)
        }
    }

    func testCanonicalHandsAreRecognised() throws {
        // Varianten 0 und 1: Grundhaltung rechts sowie gespiegelt/gedreht/skaliert
        for h in fx.hands where h.variant < 2 {
            XCTAssertEqual(h.top1, h.letter, "\(h.alphabet) \(h.letter) v\(h.variant)")
            let a = alphabet(h.alphabet)
            let f = try XCTUnwrap(FeatureExtractor.features(HandObservation(xy: h.points)))
            XCTAssertTrue(Matcher.score(f, try XCTUnwrap(lib.letter(h.letter, in: a))).passed,
                          "\(h.alphabet) \(h.letter) besteht die eigene Vorlage nicht")
        }
    }

    func testFeedbackMatchesPython() throws {
        for c in fx.feedback {
            let a = alphabet(c.alphabet)
            let letter = try XCTUnwrap(lib.letter(c.target, in: a))
            let f = try XCTUnwrap(FeatureExtractor.features(HandObservation(xy: c.points)))
            let hints = FeedbackGenerator.hints(f, for: letter)
            XCTAssertEqual(hints.first?.feature?.rawValue, c.expected_first, c.note)
            XCTAssertEqual(hints.first?.de, c.expected_de, c.note)
            XCTAssertEqual(hints.first?.en, c.expected_en, c.note)
        }
    }

    func testMotionMatchesPython() throws {
        XCTAssertFalse(fx.motion.isEmpty)
        for c in fx.motion {
            let a = alphabet(c.alphabet)
            let letter = try XCTUnwrap(lib.letter(c.target, in: a))
            let frames = c.frames.map { HandObservation(xy: $0) }
            let r = try XCTUnwrap(MotionMatcher.evaluate(frames, letter: letter))
            let label = "\(c.alphabet) \(c.target) \(c.kind ?? "ok") mirror=\(c.mirror)"
            XCTAssertEqual(r.pathScore, c.expected_path_score, accuracy: 1e-6, label)
            XCTAssertEqual(r.shape.score, c.expected_shape_score, accuracy: 1e-6, label)
            XCTAssertEqual(r.passed, c.expect_pass, label)
        }
    }
}
