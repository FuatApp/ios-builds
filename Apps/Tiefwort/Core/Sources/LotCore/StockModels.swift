import Foundation

/// Die zwei Wortwelten. Unabhängig von der App-Sprache wählbar.
public enum WordWorld: String, Codable, CaseIterable, Sendable, Identifiable {
    case de
    case en

    public var id: String { rawValue }
    /// Ein Bit im Duell-Code.
    public var codeBit: UInt64 { self == .de ? 0 : 1 }
    public init(codeBit: UInt64) { self = codeBit == 0 ? .de : .en }
}

extension KeyedDecodingContainer {
    /// Kennungen dürfen als Text oder Zahl im JSON stehen.
    func lotText(_ key: Key) throws -> String {
        if let text = try? decode(String.self, forKey: key) { return text }
        if let number = try? decode(Int.self, forKey: key) { return String(number) }
        throw DecodingError.dataCorruptedError(forKey: key, in: self, debugDescription: "weder Text noch Zahl")
    }

    func lotTextIfPresent(_ key: Key) -> String? {
        if let text = try? decodeIfPresent(String.self, forKey: key) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let number = try? decodeIfPresent(Int.self, forKey: key) { return String(number) }
        return nil
    }
}

/// Ein Häufigkeitsband des Testwortschatzes (Ränge rankFrom…rankTo).
public struct SoundingBand: Decodable, Sendable, Equatable {
    public let id: String
    public let rankFrom: Int
    public let rankTo: Int
    public let words: [String]

    public init(id: String, rankFrom: Int, rankTo: Int, words: [String]) {
        self.id = id
        self.rankFrom = rankFrom
        self.rankTo = rankTo
        self.words = words
    }

    private enum Field: String, CodingKey { case id, rankFrom, rankTo, words }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Field.self)
        id = try box.lotText(.id)
        rankFrom = try box.decode(Int.self, forKey: .rankFrom)
        rankTo = try box.decode(Int.self, forKey: .rankTo)
        words = try box.decode([String].self, forKey: .words)
    }

    /// Anzahl Ränge, die das Band vertritt.
    public var span: Int { max(0, rankTo - rankFrom + 1) }
    /// Bandmitte auf der logarithmischen Rangachse.
    public var logMiddle: Double {
        (log(Double(max(1, rankFrom))) + log(Double(max(1, rankTo)))) / 2
    }
}

/// Inhalt von test-<welt>.json.
public struct SoundingStock: Decodable, Sendable, Equatable {
    public let lang: String
    public let version: String
    public let universe: Int
    public let bands: [SoundingBand]
    public let pseudo: [String]

    public init(lang: String, version: String, universe: Int, bands: [SoundingBand], pseudo: [String]) {
        self.lang = lang
        self.version = version
        self.universe = universe
        self.bands = bands
        self.pseudo = pseudo
    }

    private enum Field: String, CodingKey { case lang, version, universe, bands, pseudo }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Field.self)
        lang = try box.lotText(.lang)
        version = box.lotTextIfPresent(.version) ?? "1"
        universe = try box.decode(Int.self, forKey: .universe)
        bands = try box.decode([SoundingBand].self, forKey: .bands)
        pseudo = try box.decode([String].self, forKey: .pseudo)
    }
}

/// Ein Lerneintrag aus learn-<welt>.json (Wörterbuchseite).
public struct GlossEntry: Decodable, Sendable, Hashable, Identifiable {
    public let id: String
    public let w: String
    public let rank: Int
    public let pos: String
    public let g: String?
    public let def: String
    public let ex: String?
    public let ety: String?
    public let safe: Bool
    public let src: String?

    public init(id: String, w: String, rank: Int, pos: String, g: String? = nil, def: String,
                ex: String? = nil, ety: String? = nil, safe: Bool = true, src: String? = nil) {
        self.id = id
        self.w = w
        self.rank = rank
        self.pos = pos
        self.g = g
        self.def = def
        self.ex = ex
        self.ety = ety
        self.safe = safe
        self.src = src
    }

    private enum Field: String, CodingKey { case id, w, rank, pos, g, def, ex, ety, safe, src }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Field.self)
        id = try box.lotText(.id)
        w = try box.decode(String.self, forKey: .w)
        rank = try box.decode(Int.self, forKey: .rank)
        pos = box.lotTextIfPresent(.pos) ?? ""
        g = box.lotTextIfPresent(.g)
        def = try box.decode(String.self, forKey: .def)
        ex = box.lotTextIfPresent(.ex)
        ety = box.lotTextIfPresent(.ety)
        // Familienfilter: fehlt die Angabe, gilt der Eintrag als nicht freigegeben.
        safe = (try? box.decodeIfPresent(Bool.self, forKey: .safe)) ?? false
        src = box.lotTextIfPresent(.src)
    }

    /// Vergleichsform des Stichworts (für „in der Lotung als bekannt markiert“).
    public var headKey: String { GlossEntry.headKey(w) }

    public static func headKey(_ word: String) -> String {
        word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

/// Lädt die Wortdaten einer Welt aus einem Bundle (App und Widget lesen dieselben Dateien).
public enum StockShelf {
    public static func url(_ name: String, in bundle: Bundle) -> URL? {
        bundle.url(forResource: name, withExtension: "json")
            ?? bundle.url(forResource: name, withExtension: "json", subdirectory: "Lexicon")
    }

    public static func sounding(_ world: WordWorld, in bundle: Bundle) -> SoundingStock? {
        guard let file = url("test-\(world.rawValue)", in: bundle), let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(SoundingStock.self, from: data)
    }

    public static func gloss(_ world: WordWorld, in bundle: Bundle) -> [GlossEntry] {
        guard let file = url("learn-\(world.rawValue)", in: bundle), let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([GlossEntry].self, from: data)) ?? []
    }
}
