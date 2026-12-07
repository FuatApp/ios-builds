import Foundation

public enum Alphabet: String, CaseIterable, Sendable {
    /// Deutsche Gebärdensprache: 26 Buchstaben + Ä, Ö, Ü, SCH
    case dgs
    /// American Sign Language: 26 Buchstaben
    case asl
}

/// Wie sicher die kodierte Handform belegt ist. "niedrig" = vor Release durch gehörlose
/// Lehrkraft bestätigen lassen; die App zeigt solche Buchstaben bis dahin nicht an.
public enum Certainty: String, Sendable {
    case hoch, mittel, niedrig
}

public struct FeatureTarget: Sendable, Equatable {
    public var value: Double
    public var tolerance: Double
    public var weight: Double
}

public struct MotionSpec: Sendable, Equatable {
    public var track: Joint
    public var path: [Vec2]
    public var minExtent: Double
    public var hintDE: String
    public var hintEN: String
}

public struct LetterTemplate: Sendable {
    public var id: String
    public var glyph: String
    public var alphabet: Alphabet
    public var certainty: Certainty
    public var descriptionDE: String
    public var descriptionEN: String
    public var note: String?
    /// In Merkmalsreihenfolge; nur Merkmale mit Gewicht > 0 zählen.
    public var targets: [(Feature, FeatureTarget)]
    public var motion: MotionSpec?

    public var isMotion: Bool { motion != nil }

    public func target(_ f: Feature) -> FeatureTarget? {
        targets.first(where: { $0.0 == f })?.1
    }
}

public enum TemplateError: Error, Equatable {
    case missingResource
    case unknownFeature(String)
    case unknownJoint(String)
    case unknownAlphabet(String)
    case unknownCertainty(String)
    case missingDefault(String)
}

/// Alle Vorlagen aus handshapes.json (erzeugt von tools/gebaerde_check.py).
public struct TemplateLibrary: Sendable {
    public let version: Int
    public let constants: [String: Double]
    public let rStraightFromFile: [Finger: Double]
    private let byAlphabet: [Alphabet: [LetterTemplate]]

    public func letters(_ a: Alphabet) -> [LetterTemplate] { byAlphabet[a] ?? [] }
    public func staticLetters(_ a: Alphabet) -> [LetterTemplate] { letters(a).filter { !$0.isMotion } }
    public func letter(_ glyph: String, in a: Alphabet) -> LetterTemplate? {
        letters(a).first(where: { $0.glyph == glyph })
    }

    public static func bundled() throws -> TemplateLibrary {
        guard let url = Bundle.module.url(forResource: "handshapes", withExtension: "json") else {
            throw TemplateError.missingResource
        }
        return try TemplateLibrary(data: Data(contentsOf: url))
    }

    public init(data: Data) throws {
        let raw = try JSONDecoder().decode(RawFile.self, from: data)
        version = raw.version
        var consts: [String: Double] = [:]
        for (k, v) in raw.constants.scalars { consts[k] = v }
        constants = consts
        var rs: [Finger: Double] = [:]
        for (k, v) in raw.constants.r_straight {
            if let f = Finger(rawValue: k) { rs[f] = v }
        }
        rStraightFromFile = rs

        var out: [Alphabet: [LetterTemplate]] = [:]
        for (alphaKey, block) in raw.alphabets {
            guard let alpha = Alphabet(rawValue: alphaKey) else { throw TemplateError.unknownAlphabet(alphaKey) }
            var letters: [LetterTemplate] = []
            for L in block.letters {
                var targets: [(Feature, FeatureTarget)] = []
                for name in L.targets.keys {
                    guard Feature(rawValue: name) != nil else { throw TemplateError.unknownFeature(name) }
                }
                for feature in Feature.allCases {
                    guard let entry = L.targets[feature.rawValue] else { continue }
                    guard let def = raw.defaults[feature.rawValue] else {
                        throw TemplateError.missingDefault(feature.rawValue)
                    }
                    let t: FeatureTarget
                    switch entry {
                    case .number(let v):
                        t = FeatureTarget(value: v, tolerance: def.tol ?? 1, weight: def.w ?? 1)
                    case .object(let o):
                        t = FeatureTarget(value: o.v ?? def.v ?? 0, tolerance: o.tol ?? def.tol ?? 1,
                                          weight: o.w ?? def.w ?? 1)
                    }
                    targets.append((feature, t))
                }
                var motion: MotionSpec?
                if let m = L.motion {
                    guard let j = Joint(name: m.track) else { throw TemplateError.unknownJoint(m.track) }
                    motion = MotionSpec(track: j, path: m.path.map { Vec2($0[0], $0[1]) },
                                        minExtent: m.min_extent, hintDE: m.hint_de, hintEN: m.hint_en)
                }
                guard let cert = Certainty(rawValue: L.certainty) else {
                    throw TemplateError.unknownCertainty(L.certainty)
                }
                letters.append(LetterTemplate(id: L.id, glyph: L.glyph, alphabet: alpha, certainty: cert,
                                              descriptionDE: L.description_de, descriptionEN: L.description_en,
                                              note: L.note, targets: targets, motion: motion))
            }
            out[alpha] = letters
        }
        byAlphabet = out
    }
}

// MARK: - Rohformat der JSON-Datei

private struct RawFile: Decodable {
    let version: Int
    let constants: RawConstants
    let defaults: [String: RawTarget]
    let alphabets: [String: RawAlphabet]
}

private struct RawConstants: Decodable {
    let r_straight: [String: Double]
    let scalars: [String: Double]

    private struct Key: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        var rs: [String: Double] = [:]
        var sc: [String: Double] = [:]
        for k in c.allKeys {
            if k.stringValue == "r_straight" {
                rs = try c.decode([String: Double].self, forKey: k)
            } else if let v = try? c.decode(Double.self, forKey: k) {
                sc[k.stringValue] = v
            }
        }
        r_straight = rs
        scalars = sc
    }
}

private struct RawTarget: Decodable {
    let v: Double?
    let tol: Double?
    let w: Double?
}

private enum RawEntry: Decodable {
    case number(Double)
    case object(RawTarget)

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let d = try? c.decode(Double.self) {
            self = .number(d)
        } else {
            self = .object(try c.decode(RawTarget.self))
        }
    }
}

private struct RawMotion: Decodable {
    let track: String
    let path: [[Double]]
    let min_extent: Double
    let hint_de: String
    let hint_en: String
}

private struct RawLetter: Decodable {
    let id: String
    let glyph: String
    let certainty: String
    let description_de: String
    let description_en: String
    let note: String?
    let targets: [String: RawEntry]
    let motion: RawMotion?
}

private struct RawAlphabet: Decodable {
    let name: String
    let title_de: String
    let letters: [RawLetter]
}
