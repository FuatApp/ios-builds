import Foundation

/// Crockford-Base32 (ohne I, L, O, U); beim Lesen werden O→0 und I/L→1 nachsichtig gedeutet.
public enum Crockford32 {
    static let symbols = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

    public static func encode(_ value: UInt64, length: Int) -> String {
        var chars: [Character] = []
        for position in stride(from: length - 1, through: 0, by: -1) {
            chars.append(symbols[Int((value >> UInt64(position * 5)) & 0x1F)])
        }
        return String(chars)
    }

    public static func decode(_ text: String) -> UInt64? {
        guard text.count <= 12 else { return nil }
        var value: UInt64 = 0
        for raw in text.uppercased() {
            let symbol: Character
            switch raw {
            case "O": symbol = "0"
            case "I", "L": symbol = "1"
            default: symbol = raw
            }
            guard let digit = symbols.firstIndex(of: symbol) else { return nil }
            value = (value << 5) | UInt64(digit)
        }
        return value
    }
}

/// CRC-16/CCITT-FALSE (Polynom 0x1021, Start 0xFFFF).
public enum Check16 {
    public static func ccitt(_ bytes: [UInt8]) -> UInt16 {
        var crc: UInt16 = 0xFFFF
        for byte in bytes {
            crc ^= UInt16(byte) << 8
            for _ in 0..<8 {
                crc = (crc & 0x8000) != 0 ? (crc << 1) ^ 0x1021 : crc << 1
            }
        }
        return crc
    }
}

/// Duell-Code `L-XXXX-XXXX-XXXX` (12 Zeichen Crockford-Base32 = 60 Bit):
/// Version 2 Bit · Rolle 1 · Welt 1 · Startwert 32 · Punkte 4 (0–10) · Zeit 4 (8-s-Schritte) · CRC-16 über die 44 Nutzbits.
/// 32 Bit Startwert und CRC-16 passen nicht in 8 Zeichen, daher drei Vierergruppen.
public struct DuelTicket: Sendable, Equatable {
    public enum Side: UInt64, Sendable {
        /// Herausforderung: Startwert + Punkte des Herausforderers.
        case challenge = 0
        /// Antwort des Freundes an den Herausforderer.
        case reply = 1
    }

    public static let version: UInt64 = 1
    public static let maxScore = 10
    public static let secondsPerStep = 8

    public let role: Side
    public let world: WordWorld
    public let seed: UInt32
    public let score: Int
    public let timeSteps: Int

    public init(role: Side, world: WordWorld, seed: UInt32, score: Int, seconds: Int) {
        self.role = role
        self.world = world
        self.seed = seed
        self.score = min(DuelTicket.maxScore, max(0, score))
        let steps = (max(0, seconds) + DuelTicket.secondsPerStep - 1) / DuelTicket.secondsPerStep
        timeSteps = min(15, steps)
    }

    private init(role: Side, world: WordWorld, seed: UInt32, score: Int, timeSteps: Int) {
        self.role = role
        self.world = world
        self.seed = seed
        self.score = score
        self.timeSteps = timeSteps
    }

    /// Gespielte Zeit, auf 8 s aufgerundet.
    public var seconds: Int { timeSteps * DuelTicket.secondsPerStep }

    var payload: UInt64 {
        var bits = DuelTicket.version & 0x3
        bits = (bits << 1) | role.rawValue
        bits = (bits << 1) | world.codeBit
        bits = (bits << 32) | UInt64(seed)
        bits = (bits << 4) | UInt64(score & 0xF)
        bits = (bits << 4) | UInt64(timeSteps & 0xF)
        return bits
    }

    static func checksum(_ payload: UInt64) -> UInt16 {
        let bytes = (0..<6).reversed().map { UInt8((payload >> UInt64($0 * 8)) & 0xFF) }
        return Check16.ccitt(bytes)
    }

    /// Nur die zwölf Zeichen ohne Gliederung.
    public var compact: String {
        let full = (payload << 16) | UInt64(DuelTicket.checksum(payload))
        return Crockford32.encode(full, length: 12)
    }

    /// Lesbarer Code `L-XXXX-XXXX-XXXX`.
    public var code: String {
        let raw = Array(compact)
        return "L-" + String(raw[0..<4]) + "-" + String(raw[4..<8]) + "-" + String(raw[8..<12])
    }

    /// Liest einen Code (mit/ohne „L-“, Bindestriche, Leerzeichen, Kleinbuchstaben). Tippfehler → nil.
    public static func parse(_ text: String) -> DuelTicket? {
        var cleaned = text.uppercased().filter { !$0.isWhitespace && $0 != "-" }
        if cleaned.count == 13 && cleaned.hasPrefix("L") { cleaned.removeFirst() }
        guard cleaned.count == 12, let full = Crockford32.decode(cleaned) else { return nil }
        let payload = full >> 16
        guard UInt16(full & 0xFFFF) == checksum(payload) else { return nil }
        let steps = Int(payload & 0xF)
        let score = Int((payload >> 4) & 0xF)
        let seed = UInt32((payload >> 8) & 0xFFFF_FFFF)
        let world = WordWorld(codeBit: (payload >> 40) & 0x1)
        let roleBit = (payload >> 41) & 0x1
        let version = (payload >> 42) & 0x3
        guard version == DuelTicket.version, score <= DuelTicket.maxScore, let role = Side(rawValue: roleBit) else { return nil }
        return DuelTicket(role: role, world: world, seed: seed, score: score, timeSteps: steps)
    }

    /// Code aus einem Link `wortlot://d/<Code>` oder `…/d.html?c=<Code>` oder reinem Text.
    public static func find(in text: String) -> DuelTicket? {
        if let direct = parse(text) { return direct }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let parts = URLComponents(string: trimmed) {
            if let value = parts.queryItems?.first(where: { $0.name == "c" })?.value, let ticket = parse(value) {
                return ticket
            }
            if let last = parts.path.split(separator: "/").last, let ticket = parse(String(last)) {
                return ticket
            }
        }
        let pattern = #"L-?[0-9A-Za-z]{4}-?[0-9A-Za-z]{4}-?[0-9A-Za-z]{4}"#
        if let range = trimmed.range(of: pattern, options: .regularExpression) {
            return parse(String(trimmed[range]))
        }
        return nil
    }

    public static let pageBase = "https://fuatapp.github.io/appsjedewoche-legal/wortlot/d.html?c="

    public var shareURL: URL? { URL(string: DuelTicket.pageBase + code) }
    public var appURL: URL? { URL(string: "wortlot://d/" + code) }

    /// Antwort des Freundes auf diese Herausforderung (gleicher Startwert, gleiche Welt).
    public func answer(score: Int, seconds: Int) -> DuelTicket {
        DuelTicket(role: .reply, world: world, seed: seed, score: score, seconds: seconds)
    }
}
