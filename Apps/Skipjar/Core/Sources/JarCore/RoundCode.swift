import Foundation

/// Einladung in eine Freunde-Runde: alles, was ein Freund braucht, um dieselbe Runde anzulegen.
public struct Invitation: Equatable, Sendable {
    public var roundID: String
    public var vice: Vice
    public var stretch: Stretch
    public var start: DayStamp
    public var length: Int
    public var host: String
    public var label: String?

    public init(roundID: String, vice: Vice, stretch: Stretch, start: DayStamp, length: Int, host: String, label: String? = nil) {
        self.roundID = roundID
        self.vice = vice
        self.stretch = stretch
        self.start = start
        self.length = length
        self.host = host
        self.label = label
    }

    public init(pledge: Pledge, host: String) {
        self.init(roundID: pledge.id, vice: pledge.vice, stretch: pledge.stretch, start: pledge.start,
                  length: pledge.length, host: host, label: pledge.label)
    }

    public func makePledge() -> Pledge {
        Pledge(id: roundID, vice: vice, stretch: stretch, start: start, length: length, label: label)
    }
}

/// Tagesstand eines Mitglieds, den es in den Gruppenchat teilt.
public struct Standing: Equatable, Sendable {
    public var roundID: String
    public var nickname: String
    /// Tag der Runde (1-basiert), an dem der Stand erzeugt wurde.
    public var dayNumber: Int
    public var kept: Int
    public var slips: Int

    public init(roundID: String, nickname: String, dayNumber: Int, kept: Int, slips: Int) {
        self.roundID = roundID
        self.nickname = nickname
        self.dayNumber = dayNumber
        self.kept = kept
        self.slips = slips
    }
}

/// Was in einem geteilten Text gefunden wurde.
public enum RoundMessage: Equatable, Sendable {
    case invitation(Invitation)
    case standing(Standing)
}

/// Kodierung ohne Server: Bytes → Crockford-Base32 mit CRC-16. Text „J-…“ (Einladung) bzw. „S-…“ (Stand),
/// Link `skipjar://j/<code>` bzw. `skipjar://s/<code>`.
public enum RoundCode {
    static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    static let epoch = DayStamp(year: 2020, month: 1, day: 1)
    static let nameLimit = 24

    // MARK: Kennung

    /// Neue Runden-Kennung: 8 Zeichen aus 40 Zufallsbits.
    public static func freshRoundID<G: RandomNumberGenerator>(using generator: inout G) -> String {
        let raw = (0..<5).map { _ in UInt8.random(in: 0...255, using: &generator) }
        return base32(raw)
    }

    public static func freshRoundID() -> String {
        var system = SystemRandomNumberGenerator()
        return freshRoundID(using: &system)
    }

    // MARK: Schreiben

    public static func text(for invitation: Invitation) -> String { "J-" + grouped(code(for: invitation)) }
    public static func text(for standing: Standing) -> String { "S-" + grouped(code(for: standing)) }
    public static func link(for invitation: Invitation) -> URL { URL(string: "skipjar://j/" + code(for: invitation))! }
    public static func link(for standing: Standing) -> URL { URL(string: "skipjar://s/" + code(for: standing))! }

    public static func code(for invitation: Invitation) -> String {
        var bytes: [UInt8] = [1,
                              UInt8(Vice.allCases.firstIndex(of: invitation.vice) ?? 0),
                              UInt8(Stretch.allCases.firstIndex(of: invitation.stretch) ?? 0)]
        let offset = max(0, min(epoch.days(until: invitation.start), 0xFFFFFF))
        bytes += [UInt8(offset >> 16 & 0xFF), UInt8(offset >> 8 & 0xFF), UInt8(offset & 0xFF)]
        bytes.append(UInt8(max(1, min(invitation.length, 255))))
        bytes += unbase32(invitation.roundID) ?? [0, 0, 0, 0, 0]
        bytes += packed(invitation.host)
        bytes += packed(invitation.label ?? "")
        return base32(sealed(bytes))
    }

    public static func code(for standing: Standing) -> String {
        var bytes: [UInt8] = [2]
        bytes += unbase32(standing.roundID) ?? [0, 0, 0, 0, 0]
        bytes += [UInt8(max(0, min(standing.dayNumber, 255))),
                  UInt8(max(0, min(standing.kept, 255))),
                  UInt8(max(0, min(standing.slips, 255)))]
        bytes += packed(standing.nickname)
        return base32(sealed(bytes))
    }

    // MARK: Lesen

    /// Sucht in beliebigem Text (Chat-Nachricht, Link) nach einer Einladung oder einem Stand.
    public static func read(_ text: String) -> RoundMessage? {
        for (kind, body) in candidates(in: text) {
            if let found = decode(kind: kind, body: body) { return found }
        }
        return nil
    }

    static func candidates(in text: String) -> [(Character, String)] {
        var out: [(Character, String)] = []
        let patterns = [#"skipjar://([jsJS])/([0-9A-Za-z]+)"#, #"(?<![0-9A-Za-z])([jsJS])-([0-9A-Za-z]{4}(?:-?[0-9A-Za-z]{1,4})+)"#]
        let whole = NSRange(text.startIndex..., in: text)
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for hit in regex.matches(in: text, range: whole) {
                guard let kindRange = Range(hit.range(at: 1), in: text), let bodyRange = Range(hit.range(at: 2), in: text) else { continue }
                out.append((Character(text[kindRange].uppercased()), String(text[bodyRange])))
            }
        }
        return out
    }

    static func decode(kind: Character, body: String) -> RoundMessage? {
        guard let raw = unbase32(body), let bytes = opened(raw), let tag = bytes.first else { return nil }
        var cursor = Reader(bytes: bytes, at: 1)
        switch (kind, tag) {
        case ("J", 1):
            guard let viceIndex = cursor.byte(), let stretchIndex = cursor.byte(),
                  viceIndex < Vice.allCases.count, stretchIndex < Stretch.allCases.count,
                  let hi = cursor.byte(), let mid = cursor.byte(), let lo = cursor.byte(),
                  let length = cursor.byte(), length > 0,
                  let idBytes = cursor.take(5), let host = cursor.name(), let label = cursor.name(), cursor.atEnd
            else { return nil }
            let offset = Int(hi) << 16 | Int(mid) << 8 | Int(lo)
            return .invitation(Invitation(roundID: base32(idBytes), vice: Vice.allCases[Int(viceIndex)],
                                          stretch: Stretch.allCases[Int(stretchIndex)], start: epoch.adding(days: offset),
                                          length: Int(length), host: host, label: label.isEmpty ? nil : label))
        case ("S", 2):
            guard let idBytes = cursor.take(5), let day = cursor.byte(), let kept = cursor.byte(), let slips = cursor.byte(),
                  let nick = cursor.name(), !nick.isEmpty, cursor.atEnd, Int(kept) + Int(slips) <= Int(day)
            else { return nil }
            return .standing(Standing(roundID: base32(idBytes), nickname: nick, dayNumber: Int(day), kept: Int(kept), slips: Int(slips)))
        default:
            return nil
        }
    }

    // MARK: Bausteine

    /// Name als Länge + UTF-8, gekürzt an einer Zeichengrenze.
    static func packed(_ name: String) -> [UInt8] {
        var kept = ""
        for symbol in name.trimmingCharacters(in: .whitespacesAndNewlines) {
            if (kept + String(symbol)).utf8.count > nameLimit { break }
            kept.append(symbol)
        }
        return [UInt8(kept.utf8.count)] + Array(kept.utf8)
    }

    static func sealed(_ bytes: [UInt8]) -> [UInt8] {
        let check = crc16(bytes)
        return bytes + [UInt8(check >> 8), UInt8(check & 0xFF)]
    }

    static func opened(_ bytes: [UInt8]) -> [UInt8]? {
        guard bytes.count > 2 else { return nil }
        let body = Array(bytes.dropLast(2))
        let stored = UInt16(bytes[bytes.count - 2]) << 8 | UInt16(bytes[bytes.count - 1])
        return crc16(body) == stored ? body : nil
    }

    /// CRC-16/CCITT-FALSE (Polynom 0x1021, Start 0xFFFF).
    public static func crc16(_ bytes: [UInt8]) -> UInt16 {
        var value: UInt16 = 0xFFFF
        for byte in bytes {
            value ^= UInt16(byte) << 8
            for _ in 0..<8 {
                value = (value & 0x8000) != 0 ? (value << 1) ^ 0x1021 : value << 1
            }
        }
        return value
    }

    static func base32(_ bytes: [UInt8]) -> String {
        var out = ""
        var buffer = 0
        var bits = 0
        for byte in bytes {
            buffer = (buffer << 8) | Int(byte)
            bits += 8
            while bits >= 5 {
                bits -= 5
                out.append(alphabet[(buffer >> bits) & 31])
            }
            buffer &= (1 << bits) - 1
        }
        if bits > 0 { out.append(alphabet[(buffer << (5 - bits)) & 31]) }
        return out
    }

    /// Crockford: Groß/klein egal, O = 0, I/L = 1, Trennzeichen werden übersprungen.
    static func unbase32(_ text: String) -> [UInt8]? {
        var out: [UInt8] = []
        var buffer = 0
        var bits = 0
        for raw in text.uppercased() {
            if raw == "-" || raw == " " { continue }
            let symbol: Character = raw == "O" ? "0" : (raw == "I" || raw == "L") ? "1" : raw
            guard let value = alphabet.firstIndex(of: symbol) else { return nil }
            buffer = (buffer << 5) | value
            bits += 5
            if bits >= 8 {
                bits -= 8
                out.append(UInt8((buffer >> bits) & 0xFF))
                buffer &= (1 << bits) - 1
            }
        }
        return out
    }

    static func grouped(_ code: String) -> String {
        var parts: [String] = []
        var rest = Substring(code)
        while !rest.isEmpty {
            parts.append(String(rest.prefix(4)))
            rest = rest.dropFirst(4)
        }
        return parts.joined(separator: "-")
    }

    struct Reader {
        let bytes: [UInt8]
        var at: Int

        var atEnd: Bool { at == bytes.count }

        mutating func byte() -> UInt8? {
            guard at < bytes.count else { return nil }
            defer { at += 1 }
            return bytes[at]
        }

        mutating func take(_ count: Int) -> [UInt8]? {
            guard at + count <= bytes.count else { return nil }
            defer { at += count }
            return Array(bytes[at..<(at + count)])
        }

        mutating func name() -> String? {
            guard let size = byte(), Int(size) <= RoundCode.nameLimit, let chunk = take(Int(size)) else { return nil }
            return String(bytes: chunk, encoding: .utf8)
        }
    }
}
