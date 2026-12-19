import XCTest
@testable import Abfahrt

/// Fahrtenbuch-Regeln: doppelte/verspätete Kurzbefehl-Aufrufe dürfen nichts kaputt machen.
/// Alle Zeiten sind fest (Berlin-Kalender), nichts hängt von Uhr oder Zeitzone des Runners ab.
final class TripLogTests: XCTestCase {

    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }()

    /// 20.10.2026, 12:00 Uhr Berlin.
    private var t0: Date {
        cal.date(from: DateComponents(year: 2026, month: 10, day: 20, hour: 12))!
    }

    private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

    // MARK: begin / end

    func testBeginCreatesOpenTrip() {
        var log = TripLog()
        let trip = log.begin(at: t0, source: .shortcut)
        XCTAssertEqual(log.trips.count, 1)
        XCTAssertTrue(trip.isOpen)
        XCTAssertEqual(trip.start, t0)
        XCTAssertEqual(trip.source, .shortcut)
        XCTAssertEqual(log.openTrip, trip)
    }

    func testDoubleBeginKeepsSameTrip() {
        var log = TripLog()
        let first = log.begin(at: t0, source: .shortcut)
        let second = log.begin(at: at(300), source: .shortcut)
        XCTAssertEqual(first.id, second.id)
        XCTAssertEqual(second.start, t0, "Startzeit der ersten Auslösung bleibt erhalten")
        XCTAssertEqual(log.trips.count, 1)
    }

    func testEndWithoutStartReturnsNilAndChangesNothing() {
        var log = TripLog()
        XCTAssertNil(log.end(at: t0))
        XCTAssertTrue(log.trips.isEmpty)
    }

    func testEndClosesTrip() throws {
        var log = TripLog()
        log.begin(at: t0, source: .shortcut)
        let closed = try XCTUnwrap(log.end(at: at(900)))
        XCTAssertEqual(closed.end, at(900))
        XCTAssertFalse(closed.isOpen)
        XCTAssertNil(log.openTrip)
        XCTAssertEqual(log.trips.count, 1)
        XCTAssertEqual(closed.duration(until: at(99_999)), 900, accuracy: 0.001)
    }

    func testDoubleEndSecondCallIsIgnored() throws {
        var log = TripLog()
        log.begin(at: t0, source: .shortcut)
        _ = try XCTUnwrap(log.end(at: at(900)))
        XCTAssertNil(log.end(at: at(1_000)), "Zweites Ende ohne offene Fahrt")
        XCTAssertEqual(log.trips.count, 1)
        XCTAssertEqual(log.trips[0].end, at(900), "Ende darf nicht überschrieben werden")
    }

    func testTooShortTripIsDiscarded() {
        var log = TripLog()
        log.begin(at: t0, source: .shortcut)
        XCTAssertNil(log.end(at: at(59)))
        XCTAssertTrue(log.trips.isEmpty, "Fahrt unter 60 s zählt nicht")
    }

    func testExactlyMinimumTripIsKept() {
        var log = TripLog()
        log.begin(at: t0, source: .shortcut)
        XCTAssertNotNil(log.end(at: at(60)))
        XCTAssertEqual(log.trips.count, 1)
    }

    func testBeginAfterEndStartsNewTrip() {
        var log = TripLog()
        let first = log.begin(at: t0, source: .shortcut)
        _ = log.end(at: at(600))
        let second = log.begin(at: at(7_200), source: .shortcut)
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertEqual(log.trips.count, 2)
        XCTAssertEqual(log.openTrip?.id, second.id)
    }

    // MARK: vergessene Fahrten

    func testForgottenOpenTripIsDiscardedOnNextBegin() {
        var log = TripLog()
        let old = log.begin(at: t0, source: .shortcut)
        let fresh = log.begin(at: at(13 * 3_600), source: .shortcut)
        XCTAssertNotEqual(old.id, fresh.id)
        XCTAssertEqual(log.trips.count, 1, "Vergessene Fahrt wird verworfen, nicht mitgezählt")
        XCTAssertEqual(log.trips[0].id, fresh.id)
        XCTAssertEqual(log.trips[0].start, at(13 * 3_600))
    }

    func testOpenTripJustBelowStaleLimitIsReused() {
        var log = TripLog()
        let first = log.begin(at: t0, source: .shortcut)
        let again = log.begin(at: at(12 * 3_600 - 60), source: .shortcut)
        XCTAssertEqual(first.id, again.id)
        XCTAssertEqual(log.trips.count, 1)
    }

    func testEndAfterStaleLimitDiscardsTrip() {
        var log = TripLog()
        log.begin(at: t0, source: .shortcut)
        XCTAssertNil(log.end(at: at(12 * 3_600 + 1)))
        XCTAssertTrue(log.trips.isEmpty)
    }

    // MARK: mergeMotion

    func testMergeMotionAddsSortedSegments() {
        var log = TripLog()
        log.mergeMotion([(start: at(7_200), end: at(8_400)),
                         (start: at(0), end: at(1_200))], now: at(10_000))
        XCTAssertEqual(log.trips.count, 2)
        XCTAssertEqual(log.trips.map(\.start), [at(0), at(7_200)])
        XCTAssertTrue(log.trips.allSatisfy { $0.source == .motion && !$0.isOpen })
    }

    func testMergeMotionTwiceDoesNotDuplicate() {
        var log = TripLog()
        let segs = [(start: at(0), end: at(1_200)), (start: at(7_200), end: at(8_400))]
        log.mergeMotion(segs, now: at(10_000))
        log.mergeMotion(segs, now: at(10_500))
        XCTAssertEqual(log.trips.count, 2)
    }

    func testMergeMotionSkipsSegmentOverlappingShortcutTrip() {
        var log = TripLog()
        log.begin(at: at(0), source: .shortcut)
        _ = log.end(at: at(1_800))
        // teilweise überlappend bzw. ganz enthalten
        log.mergeMotion([(start: at(600), end: at(2_400)),
                         (start: at(100), end: at(900))], now: at(5_000))
        XCTAssertEqual(log.trips.count, 1)
        XCTAssertEqual(log.trips[0].source, .shortcut)
    }

    func testMergeMotionSkipsSegmentOverlappingOpenTrip() {
        var log = TripLog()
        log.begin(at: at(0), source: .shortcut)
        log.mergeMotion([(start: at(300), end: at(900))], now: at(1_000))
        XCTAssertEqual(log.trips.count, 1)
        XCTAssertTrue(log.trips[0].isOpen)
    }

    func testMergeMotionIgnoresTooShortSegments() {
        var log = TripLog()
        log.mergeMotion([(start: at(0), end: at(59))], now: at(1_000))
        XCTAssertTrue(log.trips.isEmpty)
    }

    func testMergeMotionAllowsTouchingSegments() {
        var log = TripLog()
        log.begin(at: at(0), source: .shortcut)
        _ = log.end(at: at(600))
        log.mergeMotion([(start: at(600), end: at(1_200))], now: at(3_000))
        XCTAssertEqual(log.trips.count, 2, "Anschlussfahrt ohne Überlappung wird übernommen")
    }

    // MARK: summary / week

    func testSummaryCountsTripsOfTheDay() {
        var log = TripLog()
        log.mergeMotion([(start: at(0), end: at(600)),
                         (start: at(3_600), end: at(5_400)),
                         (start: at(-86_400), end: at(-86_400 + 1_000))], now: at(10_000))
        let s = log.summary(for: t0, now: at(10_000), calendar: cal)
        XCTAssertEqual(s, TripLog.DaySummary(count: 2, duration: 600 + 1_800))
    }

    func testSummaryIncludesRunningTripUntilNow() {
        var log = TripLog()
        log.begin(at: t0, source: .manual)
        let s = log.summary(for: t0, now: at(1_500), calendar: cal)
        XCTAssertEqual(s.count, 1)
        XCTAssertEqual(s.duration, 1_500, accuracy: 0.001)
    }

    func testSummaryOfEmptyDay() {
        let s = TripLog().summary(for: t0, now: t0, calendar: cal)
        XCTAssertEqual(s, TripLog.DaySummary(count: 0, duration: 0))
    }

    func testSummaryAttributesTripToStartDay() {
        var log = TripLog()
        let start = cal.date(from: DateComponents(year: 2026, month: 10, day: 20, hour: 23, minute: 50))!
        let now = start.addingTimeInterval(5_000)
        log.mergeMotion([(start: start, end: start.addingTimeInterval(1_800))], now: now)
        XCTAssertEqual(log.summary(for: start, now: now, calendar: cal).count, 1)
        let next = cal.date(byAdding: .day, value: 1, to: start)!
        XCTAssertEqual(log.summary(for: next, now: now, calendar: cal).count, 0)
    }

    func testWeekHasSevenDaysOldestFirstEndingToday() {
        var log = TripLog()
        let yesterday = at(-86_400)
        log.mergeMotion([(start: t0, end: at(600)),
                         (start: yesterday, end: yesterday.addingTimeInterval(1_200))], now: at(5_000))
        let week = log.week(endingOn: at(5_000), calendar: cal)
        XCTAssertEqual(week.count, 7)
        XCTAssertEqual(week.last?.day, cal.startOfDay(for: t0))
        XCTAssertEqual(week.first?.day, cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: t0)))
        XCTAssertEqual(week[6].summary.count, 1)
        XCTAssertEqual(week[5].summary.duration, 1_200, accuracy: 0.001)
        XCTAssertEqual(week[0].summary.count, 0)
        for i in 1..<7 { XCTAssertLessThan(week[i - 1].day, week[i].day) }
    }

    func testWeekIncludesRunningTrip() {
        var log = TripLog()
        log.begin(at: t0, source: .manual)
        let week = log.week(endingOn: at(900), calendar: cal)
        XCTAssertEqual(week[6].summary.count, 1)
        XCTAssertEqual(week[6].summary.duration, 900, accuracy: 0.001)
    }

    // MARK: prune

    func testPruneRemovesTripsOlderThan60Days() {
        var log = TripLog()
        let old = cal.date(byAdding: .day, value: -61, to: t0)!
        let recent = cal.date(byAdding: .day, value: -59, to: t0)!
        log.trips = [Trip(id: UUID(), start: old, end: old.addingTimeInterval(600), source: .motion),
                     Trip(id: UUID(), start: recent, end: recent.addingTimeInterval(600), source: .motion)]
        log.prune(now: t0, calendar: cal)
        XCTAssertEqual(log.trips.count, 1)
        XCTAssertEqual(log.trips[0].start, recent)
    }

    func testPruneUsesEndForTripsSpanningTheCutoff() {
        var log = TripLog()
        let cutoff = cal.date(byAdding: .day, value: -TripLog.retentionDays, to: t0)!
        log.trips = [Trip(id: UUID(), start: cutoff.addingTimeInterval(-600),
                          end: cutoff.addingTimeInterval(600), source: .motion)]
        log.prune(now: t0, calendar: cal)
        XCTAssertEqual(log.trips.count, 1, "Ende nach dem Stichtag: bleibt")
    }

    func testPruneRemovesOldOpenTripByStart() {
        var log = TripLog()
        let old = cal.date(byAdding: .day, value: -70, to: t0)!
        log.trips = [Trip(id: UUID(), start: old, end: nil, source: .shortcut)]
        log.prune(now: t0, calendar: cal)
        XCTAssertTrue(log.trips.isEmpty)
    }

    func testBeginPrunesOldTrips() {
        var log = TripLog()
        let old = cal.date(byAdding: .day, value: -70, to: t0)!
        log.trips = [Trip(id: UUID(), start: old, end: old.addingTimeInterval(900), source: .motion)]
        log.begin(at: t0, source: .shortcut)
        XCTAssertEqual(log.trips.count, 1)
        XCTAssertEqual(log.trips[0].start, t0)
    }

    // MARK: Codable

    func testCodableRoundtrip() throws {
        var log = TripLog()
        log.begin(at: t0, source: .shortcut)
        _ = log.end(at: at(900))
        log.begin(at: at(5_000), source: .manual)
        let data = try JSONEncoder().encode(log)
        let back = try JSONDecoder().decode(TripLog.self, from: data)
        XCTAssertEqual(back, log)
    }
}
