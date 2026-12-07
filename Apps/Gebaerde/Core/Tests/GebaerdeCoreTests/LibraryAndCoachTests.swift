import XCTest
@testable import GebaerdeCore

final class LibraryAndCoachTests: XCTestCase {
    var lib: TemplateLibrary!
    var fx: Fixtures!

    override func setUpWithError() throws {
        lib = try TemplateLibrary.bundled()
        fx = try Fixtures.load()
    }

    func testAlphabetSizes() {
        XCTAssertEqual(lib.letters(.asl).count, 26)
        XCTAssertEqual(lib.letters(.dgs).count, 30)
        XCTAssertEqual(lib.letters(.asl).map(\.glyph), "ABCDEFGHIJKLMNOPQRSTUVWXYZ".map(String.init))
        XCTAssertEqual(Array(lib.letters(.dgs).map(\.glyph).suffix(4)), ["Ä", "Ö", "Ü", "SCH"])
    }

    func testMotionLetters() {
        XCTAssertEqual(lib.letters(.asl).filter(\.isMotion).map(\.glyph), ["J", "Z"])
        XCTAssertEqual(lib.letters(.dgs).filter(\.isMotion).map(\.glyph), ["J", "Z", "Ä", "Ö", "Ü"])
    }

    func testEveryLetterHasAllFeaturesAndDescriptions() {
        for a in Alphabet.allCases {
            for L in lib.letters(a) {
                XCTAssertEqual(L.targets.count, Feature.allCases.count, L.id)
                XCTAssertFalse(L.descriptionDE.isEmpty, L.id)
                XCTAssertFalse(L.descriptionEN.isEmpty, L.id)
                for (_, t) in L.targets { XCTAssertGreaterThan(t.tolerance, 0, L.id) }
            }
        }
    }

    func testUncertainLettersAreMarkedWithNote() {
        let low = lib.letters(.dgs).filter { $0.certainty == .niedrig }
        XCTAssertTrue(Set(low.map(\.glyph)).isSuperset(of: ["F", "T", "SCH", "Ä", "Ö", "Ü"]))
        for L in low { XCTAssertNotNil(L.note, "\(L.id) ohne Begründung der Unsicherheit") }
    }

    func testConstantsInFileMatchCode() {
        XCTAssertEqual(lib.constants["r_fist"], GeometryConstants.rFist)
        XCTAssertEqual(lib.constants["min_width"], GeometryConstants.minWidth)
        XCTAssertEqual(lib.constants["spread_norm_deg"], GeometryConstants.spreadNormDeg)
        XCTAssertEqual(lib.constants["pass_score"], GeometryConstants.passScore)
        XCTAssertEqual(lib.constants["pass_max_z"], GeometryConstants.passMaxZ)
        XCTAssertEqual(lib.constants["z_cap"], GeometryConstants.zCap)
        XCTAssertEqual(lib.constants["motion_tol"], GeometryConstants.motionTol)
        XCTAssertEqual(lib.constants["min_confidence"], GeometryConstants.minConfidence)
        for f in Finger.allCases {
            XCTAssertEqual(lib.rStraightFromFile[f], GeometryConstants.rStraight[f], f.rawValue)
        }
    }

    func testCoachAcceptsCorrectAndCorrectsWrongHandshape() throws {
        let coach = Coach(library: lib, alphabet: .asl)
        let l = try XCTUnwrap(fx.hands.first { $0.alphabet == "asl" && $0.letter == "L" && $0.variant == 0 })
        XCTAssertEqual(coach.check(HandObservation(xy: l.points), target: "L").state, .correct)

        let verdict = coach.check(HandObservation(xy: l.points), target: "D")
        XCTAssertEqual(verdict.state, .adjust)
        XCTAssertFalse(verdict.hints.isEmpty)
        XCTAssertEqual(verdict.looksLike, "L")
    }

    func testCoachMotionNeedsMovement() throws {
        let coach = Coach(library: lib, alphabet: .asl)
        let still = try XCTUnwrap(fx.motion.first { $0.alphabet == "asl" && $0.target == "Z" && $0.kind == "still" })
        let v = coach.check(still.frames.map { HandObservation(xy: $0) }, target: "Z")
        XCTAssertEqual(v.state, .adjust)
        XCTAssertEqual(v.hints.last?.de, "Mit der Zeigefingerspitze ein Z in die Luft zeichnen")

        let ok = try XCTUnwrap(fx.motion.first { $0.alphabet == "asl" && $0.target == "Z" && $0.expect_pass })
        XCTAssertEqual(coach.check(ok.frames.map { HandObservation(xy: $0) }, target: "Z").state, .correct)
    }
}
