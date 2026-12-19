import Foundation
import Testing
@testable import Fangbuch

// Bewertungsfrage ab 1.3: nur nach einem neuen Fang, selten, nie unter Automation.

@Suite("LandingReviewRule")
struct LandingReviewRuleTests {
    private let day: TimeInterval = 86_400
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func notBeforeThirdLanding() {
        #expect(!LandingReviewRule.shouldAsk(landings: 1, version: "1.3", lastAskedVersion: nil,
                                             lastAskedAt: nil, now: now, automated: false))
        #expect(!LandingReviewRule.shouldAsk(landings: 2, version: "1.3", lastAskedVersion: nil,
                                             lastAskedAt: nil, now: now, automated: false))
        #expect(LandingReviewRule.shouldAsk(landings: 3, version: "1.3", lastAskedVersion: nil,
                                            lastAskedAt: nil, now: now, automated: false))
    }

    @Test func neverUnderAutomation() {
        #expect(!LandingReviewRule.shouldAsk(landings: 50, version: "1.3", lastAskedVersion: nil,
                                             lastAskedAt: nil, now: now, automated: true))
    }

    @Test func oncePerVersionAndQuietPeriod() {
        let earlier = now.addingTimeInterval(-10 * day)
        #expect(!LandingReviewRule.shouldAsk(landings: 9, version: "1.3", lastAskedVersion: "1.3",
                                             lastAskedAt: now.addingTimeInterval(-400 * day),
                                             now: now, automated: false))
        #expect(!LandingReviewRule.shouldAsk(landings: 9, version: "1.4", lastAskedVersion: "1.3",
                                             lastAskedAt: earlier, now: now, automated: false))
        #expect(LandingReviewRule.shouldAsk(landings: 9, version: "1.4", lastAskedVersion: "1.3",
                                            lastAskedAt: now.addingTimeInterval(-121 * day),
                                            now: now, automated: false))
    }
}

/// Zählt, wie oft der System-Dialog angestoßen worden wäre.
@MainActor
private final class DialogTally {
    var shown = 0
    func show() { shown += 1 }
}

@Suite("LandingReview")
@MainActor
struct LandingReviewTests {
    private func freshStore() -> UserDefaults {
        let name = "fangbuch.review.tests.\(UUID().uuidString)"
        let store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        return store
    }

    @Test func asksOnceAtThirdNewCatch() {
        let tally = DialogTally()
        let review = LandingReview(store: freshStore(), automated: false, version: "1.3",
                                   present: { tally.show() })
        #expect(!review.landed())
        #expect(!review.landed())
        #expect(review.landed())
        #expect(tally.shown == 1)
        for _ in 0..<20 { review.landed() }
        #expect(tally.shown == 1, "Höchstens einmal je Version.")
    }

    @Test func automationNeverAsksNorCounts() {
        let tally = DialogTally()
        let store = freshStore()
        let review = LandingReview(store: store, automated: true, version: "1.3",
                                   present: { tally.show() })
        for _ in 0..<10 { review.landed() }
        #expect(tally.shown == 0)
        #expect(store.integer(forKey: LandingReview.landingsKey) == 0)
    }

    @Test func nextVersionWaitsForQuietPeriod() {
        let tally = DialogTally()
        let store = freshStore()
        let time = FixedClock(Date(timeIntervalSince1970: 1_800_000_000))
        let first = LandingReview(store: store, automated: false, version: "1.3",
                                  clock: { time.now }, present: { tally.show() })
        for _ in 0..<3 { first.landed() }
        #expect(tally.shown == 1)
        time.now = time.now.addingTimeInterval(30 * 86_400)
        let update = LandingReview(store: store, automated: false, version: "1.4",
                                   clock: { time.now }, present: { tally.show() })
        update.landed()
        #expect(tally.shown == 1)
        time.now = time.now.addingTimeInterval(100 * 86_400)
        update.landed()
        #expect(tally.shown == 2)
    }

    @Test func testHostSharedInstanceIsAutomated() {
        // Der Test-Host hat XCTestConfigurationFilePath → die App-Instanz fragt dort nie.
        #expect(!LandingReview.shared.landed())
    }
}

private final class FixedClock: @unchecked Sendable {
    var now: Date
    init(_ start: Date) { now = start }
}
