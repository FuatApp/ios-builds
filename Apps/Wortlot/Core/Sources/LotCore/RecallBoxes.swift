import Foundation

/// Ein Wort im Wiederholungsplan (Leitner-Kästen 0–5).
public struct RecallCard: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public var box: Int
    public var dueDay: Int
    public let addedDay: Int
    public var reviews: Int

    public init(id: String, box: Int, dueDay: Int, addedDay: Int, reviews: Int = 0) {
        self.id = id
        self.box = box
        self.dueDay = dueDay
        self.addedDay = addedDay
        self.reviews = reviews
    }
}

/// Wiederholungsplan: Abstände 1/2/4/8/16/32 Tage je Kasten; richtig → +1, falsch → Kasten 1; ab Kasten 4 „sitzt“ ein Wort.
public struct RecallBoxes: Codable, Sendable, Equatable {
    public static let spacing = [1, 2, 4, 8, 16, 32]
    public static let topBox = 5
    public static let seatedFrom = 4

    public private(set) var cards: [String: RecallCard]

    public init(cards: [String: RecallCard] = [:]) {
        self.cards = cards
    }

    public static func gap(forBox box: Int) -> Int {
        spacing[min(max(box, 0), spacing.count - 1)]
    }

    /// Neues Wort in Kasten 0, fällig am nächsten Tag. Bereits vorhandene Wörter bleiben unverändert.
    public mutating func enroll(_ id: String, day: Int) {
        guard cards[id] == nil else { return }
        cards[id] = RecallCard(id: id, box: 0, dueDay: day + RecallBoxes.gap(forBox: 0), addedDay: day)
    }

    /// Wort direkt als „sitzt“ ablegen (z. B. „kannte ich schon“).
    public mutating func shelveAsKnown(_ id: String, day: Int) {
        cards[id] = RecallCard(id: id, box: RecallBoxes.topBox, dueDay: day + RecallBoxes.gap(forBox: RecallBoxes.topBox),
                               addedDay: cards[id]?.addedDay ?? day, reviews: cards[id]?.reviews ?? 0)
    }

    public func contains(_ id: String) -> Bool { cards[id] != nil }

    /// Fällige Karten, älteste Fälligkeit zuerst.
    public func due(on day: Int) -> [RecallCard] {
        cards.values.filter { $0.dueDay <= day }.sorted { ($0.dueDay, $0.id) < ($1.dueDay, $1.id) }
    }

    /// Bewertet eine Karte. Nicht fällige Karten bleiben unverändert (Üben ohne Planwirkung).
    @discardableResult
    public mutating func grade(_ id: String, correct: Bool, day: Int) -> RecallCard? {
        guard var card = cards[id], card.dueDay <= day else { return cards[id] }
        card.box = correct ? min(RecallBoxes.topBox, card.box + 1) : 1
        card.dueDay = day + RecallBoxes.gap(forBox: card.box)
        card.reviews += 1
        cards[id] = card
        return card
    }

    /// Aktiver Wortschatz: Wörter ab Kasten 4.
    public var seatedCount: Int { cards.values.filter { $0.box >= RecallBoxes.seatedFrom }.count }
    public var ids: Set<String> { Set(cards.keys) }
}
