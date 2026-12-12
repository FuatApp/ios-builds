import Foundation

/// Die Tageswörter eines Kalendertags.
public struct SlipDay: Codable, Sendable, Equatable {
    public let day: Int
    public let ids: [String]

    public init(day: Int, ids: [String]) {
        self.day = day
        self.ids = ids
    }
}

/// Kleiner Zettel für das Widget (App Group): Welt, Kante und der Plan der nächsten Tageswörter.
/// Die App plant voraus, damit das Widget auch an Tagen ohne App-Start das richtige Wort zeigt.
/// Das Lexikon liest das Widget selbst aus seinem Bundle.
public struct LotSlip: Codable, Sendable, Equatable {
    public static let groupID = "group.de.appsjedewoche.tiefwort"
    public static let fileName = "lotslip.json"

    public var world: WordWorld
    public var edgeRank: Int
    public var days: [SlipDay]
    /// Pro: Widget wechselt über den Tag durch alle Tageswörter.
    public var rotates: Bool

    public init(world: WordWorld, edgeRank: Int, days: [SlipDay], rotates: Bool) {
        self.world = world
        self.edgeRank = edgeRank
        self.days = days
        self.rotates = rotates
    }

    /// Wörter für `day`; liegt der Tag hinter dem Plan, gilt der letzte geplante Tag.
    public func ids(on day: Int) -> [String] {
        if let exact = days.first(where: { $0.day == day }) { return exact.ids }
        return days.filter { $0.day <= day }.max(by: { $0.day < $1.day })?.ids ?? days.first?.ids ?? []
    }

    /// Welches Tageswort zu einer Stunde gezeigt wird (gratis: immer das erste).
    public func wordID(day: Int, hour: Int) -> String? {
        let list = ids(on: day)
        guard !list.isEmpty else { return nil }
        guard rotates else { return list[0] }
        let slot = max(1, 24 / list.count)
        return list[min(list.count - 1, max(0, hour) / slot)]
    }

    public static func folder() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }

    public static func read(from folder: URL? = LotSlip.folder()) -> LotSlip? {
        guard let folder, let data = try? Data(contentsOf: folder.appendingPathComponent(fileName)) else { return nil }
        return try? JSONDecoder().decode(LotSlip.self, from: data)
    }

    @discardableResult
    public func write(to folder: URL? = LotSlip.folder()) -> Bool {
        guard let folder, let data = try? JSONEncoder().encode(self) else { return false }
        do {
            try data.write(to: folder.appendingPathComponent(LotSlip.fileName), options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
