import Foundation
import XCTest
@testable import GebaerdeCore

/// Synthetische Hände aus tools/gebaerde_check.py (eigenes 3D-Handmodell, keine fremden Daten).
struct Fixtures: Decodable {
    struct Hand: Decodable {
        let alphabet: String
        let letter: String
        let variant: Int
        let points: [[Double]]
        let features: [String: Double]
        let top1: String
        let own_score: Double
    }

    struct FeedbackCase: Decodable {
        let alphabet: String
        let target: String
        let points: [[Double]]
        let expected_first: String
        let expected_de: String
        let expected_en: String
        let note: String
    }

    struct MotionCase: Decodable {
        let alphabet: String
        let target: String
        let mirror: Bool
        let expect_pass: Bool
        let kind: String?
        let frames: [[[Double]]]
        let expected_path_score: Double
        let expected_shape_score: Double
    }

    let hands: [Hand]
    let feedback: [FeedbackCase]
    let motion: [MotionCase]

    static func load() throws -> Fixtures {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "synthetic_hands", withExtension: "json",
                                                  subdirectory: "Fixtures"))
        return try JSONDecoder().decode(Fixtures.self, from: Data(contentsOf: url))
    }
}

func alphabet(_ s: String) -> Alphabet { Alphabet(rawValue: s)! }
