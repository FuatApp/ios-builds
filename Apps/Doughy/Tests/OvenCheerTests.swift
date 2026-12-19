import Foundation
import Testing
@testable import Doughy

/// Bewertungsbitte (ab 1.2): nur nach Backerfolgen, selten, nie in Automation.
struct OvenCheerTests {
    private func freshStore() -> UserDefaults {
        UserDefaults(suiteName: "doughy.cheer.tests.\(UUID().uuidString)")!
    }

    private let day: TimeInterval = 86_400

    @Test func onlyRealWinsCount() {
        #expect(OvenCheer.counts(.milestone))
        #expect(OvenCheer.counts(.loaf(stars: 5)))
        #expect(OvenCheer.counts(.loaf(stars: 4)))
        #expect(!OvenCheer.counts(.loaf(stars: 3)), "Ein mäßiges Brot ist kein Erfolgsmoment")
    }

    @Test func asksOnThirdWinThenOncePerVersion() {
        let store = freshStore()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(!OvenCheer.record(.milestone, store: store, version: "1.2", now: now, automation: false))
        #expect(!OvenCheer.record(.loaf(stars: 5), store: store, version: "1.2", now: now, automation: false))
        #expect(OvenCheer.record(.milestone, store: store, version: "1.2", now: now, automation: false))
        #expect(!OvenCheer.record(.milestone, store: store, version: "1.2",
                                  now: now.addingTimeInterval(200 * day), automation: false),
                "Höchstens einmal je Version")
    }

    @Test func weakLoafDoesNotAdvanceTheCount() {
        let store = freshStore()
        for _ in 0..<5 {
            #expect(!OvenCheer.record(.loaf(stars: 2), store: store, version: "1.2", now: .now, automation: false))
        }
        #expect(store.integer(forKey: OvenCheer.winsKey) == 0)
    }

    @Test func newVersionWaitsForRestPeriod() {
        let store = freshStore()
        let first = Date(timeIntervalSince1970: 1_800_000_000)
        for _ in 0..<3 { OvenCheer.record(.milestone, store: store, version: "1.2", now: first, automation: false) }
        #expect(store.string(forKey: OvenCheer.versionKey) == "1.2")
        #expect(!OvenCheer.record(.milestone, store: store, version: "1.3",
                                  now: first.addingTimeInterval(30 * day), automation: false),
                "Neue Version, aber erst 30 Tage her")
        #expect(OvenCheer.record(.milestone, store: store, version: "1.3",
                                 now: first.addingTimeInterval(121 * day), automation: false))
    }

    @Test func automationNeverAsksNorCounts() {
        let store = freshStore()
        for _ in 0..<5 {
            #expect(!OvenCheer.record(.milestone, store: store, version: "1.2", now: .now, automation: true))
        }
        #expect(store.integer(forKey: OvenCheer.winsKey) == 0)
        #expect(!OvenCheer.mayAsk(wins: 10, lastVersion: nil, version: "1.2", lastAsked: nil,
                                  now: .now, automation: true))
    }

}
