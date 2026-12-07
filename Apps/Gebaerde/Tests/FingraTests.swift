import XCTest
import GebaerdeCore
@testable import Fingra

final class FingraTests: XCTestCase {
    private func course() throws -> Course {
        Course(library: try TemplateLibrary.bundled())
    }

    func testHiddenLettersStayHidden() throws {
        let c = try course()
        let dgs = c.letters(.dgs).map(\.glyph)
        for g in ["F", "T", "SCH", "Ä", "Ö", "Ü"] {
            XCTAssertFalse(dgs.contains(g), "\(g) ist unsicher und muss verborgen sein")
        }
        XCTAssertEqual(c.letters(.asl).count, 26)
    }

    func testTokenizer() throws {
        let c = try course()
        XCTAssertEqual(c.tokens("Lea-Marie", alphabet: .asl), ["L", "E", "A", "M", "A", "R", "I", "E"])
        XCTAssertEqual(c.tokens("Jürgen", alphabet: .asl), ["J", "U", "R", "G", "E", "N"])
        // Ü ist in DGS (noch) verborgen: der Name lässt sich dort nicht coachen.
        XCTAssertNil(c.tokens("Jürgen", alphabet: .dgs))
        XCTAssertNil(c.tokens("", alphabet: .asl))
    }

    func testWordListsOnlyUseVisibleLetters() throws {
        let c = try course()
        for a in Alphabet.allCases {
            XCTAssertFalse(c.words(a).isEmpty)
            for stage in Course.readingStages {
                XCTAssertFalse(c.readingWords(a, stage: stage).isEmpty, "Stufe \(stage.id) \(a) ohne Wörter")
            }
            XCTAssertTrue(c.words(a).contains { c.isFreeWord($0, alphabet: a) }, "\(a): kein freies Wort")
        }
    }

    func testRecallSteps() {
        let now = Date(timeIntervalSince1970: 0)
        let up = Recall.afterSuccess(level: 0, now: now)
        XCTAssertEqual(up.level, 1)
        XCTAssertEqual(up.due.timeIntervalSince(now), 6 * 3600, accuracy: 1)
        XCTAssertEqual(Recall.afterSuccess(level: Recall.maxLevel, now: now).level, Recall.maxLevel)
        XCTAssertEqual(Recall.afterMiss(level: 3, now: now).level, 1)
        XCTAssertEqual(Recall.afterMiss(level: 1, now: now).level, 0)
    }

    func testReferencePosesCoverVisibleLetters() throws {
        let c = try course()
        let book = PoseBook.bundled()
        for a in Alphabet.allCases {
            for letter in c.letters(a) {
                XCTAssertFalse(book.reference(a, letter.glyph).isEmpty, "\(a) \(letter.glyph) ohne Referenzhand")
            }
        }
    }

    /// Die synthetische Ersatz-Hand muss vom Coach als richtig erkannt werden, sonst laufen die
    /// UI-Tests im Simulator ins Leere.
    func testSyntheticPosesPassTheCoach() throws {
        let lib = try TemplateLibrary.bundled()
        let c = Course(library: lib)
        let book = PoseBook.bundled()
        for a in Alphabet.allCases {
            let coach = Coach(library: lib, alphabet: a)
            for letter in c.letters(a) where !letter.isMotion {
                let pose = try XCTUnwrap(book.pose(a, letter.glyph))
                let hand = SyntheticHandFeed.hand(pose, bounds: PoseGeometry.bounds([pose]), jitter: 0.004)
                XCTAssertEqual(coach.check(hand.observation, target: letter.glyph).state, .correct,
                               "\(a) \(letter.glyph)")
            }
            for letter in c.letters(a) where letter.isMotion {
                let frames = try XCTUnwrap(book.frames(a, letter.glyph))
                let b = PoseGeometry.bounds(frames)
                let hands = frames.map { SyntheticHandFeed.hand($0, bounds: b, jitter: 0).observation }
                XCTAssertEqual(coach.check(hands, target: letter.glyph).state, .correct, "\(a) \(letter.glyph)")
            }
        }
    }
}
