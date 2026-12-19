import XCTest
@testable import Belegtresor

final class RatingInviteTests: XCTestCase {

    private func freshDefaults() -> UserDefaults {
        let name = "rating.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    func testFirstAskOnlyAtThirdNewEntry() {
        let defaults = freshDefaults()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertFalse(RatingInvite.register(defaults: defaults, now: now, automated: false))
        XCTAssertFalse(RatingInvite.register(defaults: defaults, now: now, automated: false))
        XCTAssertTrue(RatingInvite.register(defaults: defaults, now: now, automated: false))
        XCTAssertEqual(defaults.object(forKey: RatingInvite.lastAskedKey) as? Date, now)
    }

    func testAfterAskingWaitsForThreeNewEntriesAndQuietDays() {
        let defaults = freshDefaults()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        for _ in 0..<3 { RatingInvite.register(defaults: defaults, now: start, automated: false) }

        let soon = start.addingTimeInterval(30 * 86_400)
        for _ in 0..<5 {
            XCTAssertFalse(RatingInvite.register(defaults: defaults, now: soon, automated: false),
                           "Innerhalb von 120 Tagen keine zweite Bitte")
        }
        let later = start.addingTimeInterval(Double(RatingInvite.quietDays) * 86_400)
        XCTAssertTrue(RatingInvite.register(defaults: defaults, now: later, automated: false),
                      "Nach 120 Tagen und genug neuen Einträgen wieder erlaubt")
        XCTAssertFalse(RatingInvite.register(defaults: defaults, now: later, automated: false),
                       "Zählung beginnt nach der Bitte neu")
    }

    func testNeverUnderAutomation() {
        let defaults = freshDefaults()
        let now = Date()
        for _ in 0..<10 {
            XCTAssertFalse(RatingInvite.register(defaults: defaults, now: now, automated: true))
        }
        XCTAssertEqual(defaults.integer(forKey: RatingInvite.entriesKey), 0, "Tests zählen nicht mit")
        XCTAssertFalse(RatingInvite.isDue(newEntries: 99, lastAsked: nil, now: now, automated: true))
    }

    func testRuleBoundaries() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertFalse(RatingInvite.isDue(newEntries: 2, lastAsked: nil, now: now, automated: false))
        XCTAssertTrue(RatingInvite.isDue(newEntries: 3, lastAsked: nil, now: now, automated: false))
        let justBefore = now.addingTimeInterval(-(Double(RatingInvite.quietDays) * 86_400 - 60))
        XCTAssertFalse(RatingInvite.isDue(newEntries: 3, lastAsked: justBefore, now: now, automated: false))
    }
}
