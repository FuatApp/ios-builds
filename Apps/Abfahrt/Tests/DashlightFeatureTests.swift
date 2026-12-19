import XCTest
@testable import Abfahrt

// MARK: - Parkscheibe

final class ParkingDiscTests: XCTestCase {

    private func calendar(_ zone: String) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        return c
    }

    private var berlin: Calendar { calendar("Europe/Berlin") }
    private var utc: Calendar { calendar("UTC") }

    private func date(_ cal: Calendar, _ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int, _ s: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min, second: s))!
    }

    private func wall(_ cal: Calendar, _ d: Date) -> String {
        let c = cal.dateComponents([.hour, .minute, .second], from: d)
        return String(format: "%02d:%02d:%02d", c.hour!, c.minute!, c.second!)
    }

    func testRoundsUpToNextHalfHour() {
        let cal = berlin
        XCTAssertEqual(wall(cal, ParkingDisc.discTime(arrival: date(cal, 2026, 6, 9, 14, 5), calendar: cal)), "14:30:00")
        XCTAssertEqual(wall(cal, ParkingDisc.discTime(arrival: date(cal, 2026, 6, 9, 14, 29, 59), calendar: cal)), "14:30:00")
        XCTAssertEqual(wall(cal, ParkingDisc.discTime(arrival: date(cal, 2026, 6, 9, 14, 31), calendar: cal)), "15:00:00")
    }

    /// § 13 StVO: die halbe Stunde, die dem Anhalten FOLGT. Genau auf dem Strich zählt der nächste.
    func testExactlyOnTheMarkTakesTheFollowingOne() {
        let cal = berlin
        XCTAssertEqual(wall(cal, ParkingDisc.discTime(arrival: date(cal, 2026, 6, 9, 10, 0), calendar: cal)), "10:30:00")
        XCTAssertEqual(wall(cal, ParkingDisc.discTime(arrival: date(cal, 2026, 6, 9, 10, 30), calendar: cal)), "11:00:00")
    }

    func testFractionOfASecondBeforeTheMarkStaysBeforeIt() {
        let cal = berlin
        let arrival = date(cal, 2026, 6, 9, 10, 29, 59).addingTimeInterval(0.7)
        XCTAssertEqual(wall(cal, ParkingDisc.discTime(arrival: arrival, calendar: cal)), "10:30:00")
    }

    func testCrossesMidnight() {
        let cal = berlin
        let disc = ParkingDisc.discTime(arrival: date(cal, 2026, 6, 9, 23, 45), calendar: cal)
        XCTAssertEqual(disc, date(cal, 2026, 6, 10, 0, 0))
    }

    func testEndTimeAddsAllowedMinutes() {
        let cal = berlin
        let end = ParkingDisc.endTime(arrival: date(cal, 2026, 6, 9, 8, 54), allowedMinutes: 120, calendar: cal)
        XCTAssertEqual(wall(cal, end), "11:00:00")
    }

    /// 29.03.2026: 02:00 MEZ springt auf 03:00 MESZ. 01:50 MEZ → zehn echte Minuten → 03:00 MESZ.
    func testSpringForwardSkipsMissingHour() {
        let cal = berlin
        let arrival = date(utc, 2026, 3, 29, 0, 50)
        XCTAssertEqual(wall(cal, arrival), "01:50:00")
        let disc = ParkingDisc.discTime(arrival: arrival, calendar: cal)
        XCTAssertEqual(disc.timeIntervalSince(arrival), 600, accuracy: 0.001)
        XCTAssertEqual(wall(cal, disc), "03:00:00")
        let end = ParkingDisc.endTime(arrival: arrival, allowedMinutes: 120, calendar: cal)
        XCTAssertEqual(end.timeIntervalSince(disc), 7_200, accuracy: 0.001, "Parkdauer läuft in echter Zeit")
        XCTAssertEqual(wall(cal, end), "05:00:00")
    }

    /// 25.10.2026: 03:00 MESZ fällt auf 02:00 MEZ. Beide Durchläufe der Stunde 02 bleiben korrekt.
    func testFallBackHandlesRepeatedHour() {
        let cal = berlin
        let firstPass = date(utc, 2026, 10, 25, 0, 50)
        XCTAssertEqual(wall(cal, firstPass), "02:50:00")
        let discFirst = ParkingDisc.discTime(arrival: firstPass, calendar: cal)
        XCTAssertEqual(discFirst.timeIntervalSince(firstPass), 600, accuracy: 0.001)
        XCTAssertEqual(wall(cal, discFirst), "02:00:00")

        let secondPass = date(utc, 2026, 10, 25, 1, 10)
        XCTAssertEqual(wall(cal, secondPass), "02:10:00")
        let discSecond = ParkingDisc.discTime(arrival: secondPass, calendar: cal)
        XCTAssertEqual(discSecond.timeIntervalSince(secondPass), 1_200, accuracy: 0.001)
        XCTAssertEqual(wall(cal, discSecond), "02:30:00")
    }

    func testHalfHourOffsetZoneUsesWallClock() {
        let cal = calendar("Asia/Kolkata")
        let disc = ParkingDisc.discTime(arrival: date(cal, 2026, 6, 9, 10, 5), calendar: cal)
        XCTAssertEqual(wall(cal, disc), "10:30:00")
    }

    func testAlertsSkipLeadWhenTooClose() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let far = ParkingAlerts.schedule(endsAt: now.addingTimeInterval(3_600), now: now)
        XCTAssertEqual(far.map(\.id), [ParkingAlerts.soonID, ParkingAlerts.endID])
        XCTAssertEqual(far[0].date, now.addingTimeInterval(3_000))
        let close = ParkingAlerts.schedule(endsAt: now.addingTimeInterval(300), now: now)
        XCTAssertEqual(close.map(\.id), [ParkingAlerts.endID])
        XCTAssertTrue(ParkingAlerts.schedule(endsAt: now.addingTimeInterval(-1), now: now).isEmpty)
    }

    func testReminderRemainingAndExpiry() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let r = ParkingReminder(kind: .meter, endsAt: now.addingTimeInterval(90), discTime: nil)
        XCTAssertEqual(r.remaining(at: now), 90, accuracy: 0.001)
        XCTAssertFalse(r.isExpired(at: now))
        XCTAssertEqual(r.remaining(at: now.addingTimeInterval(200)), 0)
        XCTAssertTrue(r.isExpired(at: now.addingTimeInterval(90)))
    }

    func testReminderRoundTripInStore() {
        let suite = "test.parkingReminder.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SharedStore(defaults: defaults)
        XCTAssertNil(store.parkingReminder)
        let r = ParkingReminder(kind: .disc, endsAt: Date(timeIntervalSince1970: 5_000), discTime: Date(timeIntervalSince1970: 1_000))
        store.parkingReminder = r
        XCTAssertEqual(store.parkingReminder, r)
        store.parkingReminder = nil
        XCTAssertNil(store.parkingReminder)
    }
}

// MARK: - Dauer-Text

final class DurationTextTests: XCTestCase {
    func testWholeHourHasNoZeroMinutes() {
        XCTAssertEqual(DurationText.short(3_600, units: .en), "1 h")
        XCTAssertEqual(DurationText.short(3_600, units: .de), "1 Std.")
        XCTAssertEqual(DurationText.short(7_200, units: .en), "2 h")
    }

    func testHoursAndMinutes() {
        XCTAssertEqual(DurationText.short(4_320, units: .en), "1 h 12 min")
        XCTAssertEqual(DurationText.short(4_320, units: .de), "1 Std. 12 Min.")
    }

    func testMinutesOnly() {
        XCTAssertEqual(DurationText.short(47 * 60, units: .en), "47 min")
        XCTAssertEqual(DurationText.short(47 * 60, units: .de), "47 Min.")
    }

    func testEdgeValues() {
        XCTAssertEqual(DurationText.short(0, units: .en), "0 min")
        XCTAssertEqual(DurationText.short(59, units: .en), "0 min")
        XCTAssertEqual(DurationText.short(-30, units: .en), "0 min")
        XCTAssertEqual(DurationText.short(.nan, units: .en), "0 min")
        XCTAssertEqual(DurationText.short(3_659, units: .en), "1 h")
    }
}

// MARK: - Einrichtungs-Check

final class SetupDoctorTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 2_000_000)

    private func trip(_ startAgo: TimeInterval, _ length: TimeInterval = 600, source: TripSource = .motion) -> Trip {
        let start = now.addingTimeInterval(-startAgo)
        return Trip(id: UUID(), start: start, end: start.addingTimeInterval(length), source: source)
    }

    func testWidgetNeverSeen() {
        XCTAssertEqual(SetupDoctor.widget(seen: [], trips: [], now: now), .never)
        XCTAssertEqual(SetupDoctor.WidgetVerdict.never.light, .action)
    }

    func testWidgetSeenWithoutTripIsOnlyActive() {
        let seen = now.addingTimeInterval(-3_600)
        XCTAssertEqual(SetupDoctor.widget(seen: [seen], trips: [], now: now), .active(seen))
    }

    func testWidgetSeenDuringTripIsReportedAsSuch() {
        let seen = now.addingTimeInterval(-3_000)
        let t = trip(3_300)
        XCTAssertEqual(SetupDoctor.widget(seen: [seen], trips: [t], now: now), .activeDuringTrip(seen))
    }

    func testWidgetSeenDuringOpenTripCountsUntilNow() {
        let seen = now.addingTimeInterval(-60)
        let open = Trip(id: UUID(), start: now.addingTimeInterval(-600), end: nil, source: .shortcut)
        XCTAssertEqual(SetupDoctor.widget(seen: [seen], trips: [open], now: now), .activeDuringTrip(seen))
    }

    func testOldWidgetSightingIsStale() {
        let seen = now.addingTimeInterval(-SetupDoctor.staleAfter - 1)
        XCTAssertEqual(SetupDoctor.widget(seen: [seen], trips: [], now: now), .stale(seen))
        XCTAssertEqual(SetupDoctor.WidgetVerdict.stale(seen).light, .action)
    }

    func testAutomationNever() {
        XCTAssertEqual(SetupDoctor.automation(lastRun: nil, trips: [], now: now), .never)
    }

    func testAutomationRan() {
        let last = now.addingTimeInterval(-3_600)
        XCTAssertEqual(SetupDoctor.automation(lastRun: last, trips: [], now: now), .ran(last))
    }

    func testDrivesAfterLastRunMeanTheAutomationDidNotArrive() {
        let last = now.addingTimeInterval(-86_400)
        let trips = [trip(3_600), trip(7_200)]
        XCTAssertEqual(SetupDoctor.automation(lastRun: last, trips: trips, now: now),
                       .missedDrives(lastRun: last, count: 2))
    }

    func testOneMissedDriveIsNotEnough() {
        let last = now.addingTimeInterval(-86_400)
        XCTAssertEqual(SetupDoctor.automation(lastRun: last, trips: [trip(3_600)], now: now), .ran(last))
    }

    func testDrivesBeforeLastRunDoNotCount() {
        let last = now.addingTimeInterval(-3_600)
        let trips = [trip(86_400), trip(90_000)]
        XCTAssertEqual(SetupDoctor.automation(lastRun: last, trips: trips, now: now), .ran(last))
    }

    func testShortcutTripsAreNotMissedDrives() {
        let trips = [trip(3_600, source: .shortcut), trip(7_200, source: .manual)]
        XCTAssertEqual(SetupDoctor.automation(lastRun: nil, trips: trips, now: now), .never)
    }

    func testVeryOldDrivesFallOutOfTheWindow() {
        let trips = [trip(SetupDoctor.missWindow + 10), trip(SetupDoctor.missWindow + 20)]
        XCTAssertEqual(SetupDoctor.automation(lastRun: nil, trips: trips, now: now), .never)
    }

    func testSystemNeeds26() {
        XCTAssertEqual(SetupDoctor.system(major: 26), .ok)
        XCTAssertEqual(SetupDoctor.system(major: 18), .action)
    }
}

// MARK: - Eigene Töne

final class CustomSoundTests: XCTestCase {
    private let id = UUID()
    private var sound: CustomSound { CustomSound(id: id, name: "Hupe", fileName: "a.m4a", duration: 8) }

    private func settings(_ set: SoundSet) -> Settings {
        var s = Settings()
        s.soundSet = set
        return s
    }

    func testDefaultFollowsSelectedSet() {
        let source = SoundResolver.source(for: .start, settings: settings(.winter), assignment: SoundAssignment(),
                                          library: [], isPro: true)
        XCTAssertEqual(source, .bundled("greet_winter"))
    }

    func testFreeOnlyPlaysClassic() {
        let assignment = SoundAssignment(start: .set(.night), end: nil)
        XCTAssertEqual(SoundResolver.source(for: .start, settings: settings(.winter), assignment: assignment,
                                            library: [], isPro: false), .bundled("greet_classic"))
        XCTAssertEqual(SoundResolver.source(for: .end, settings: settings(.winter), assignment: assignment,
                                            library: [], isPro: false), .bundled("arrive_classic"))
    }

    func testStartAndEndAreAssignedSeparately() {
        let assignment = SoundAssignment(start: .custom(id), end: .set(.spring))
        XCTAssertEqual(SoundResolver.source(for: .start, settings: settings(.classic), assignment: assignment,
                                            library: [sound], isPro: true), .file("a.m4a"))
        XCTAssertEqual(SoundResolver.source(for: .end, settings: settings(.classic), assignment: assignment,
                                            library: [sound], isPro: true), .bundled("arrive_spring"))
    }

    func testCustomWithoutProFallsBack() {
        let assignment = SoundAssignment(start: .custom(id), end: nil)
        XCTAssertEqual(SoundResolver.source(for: .start, settings: settings(.classic), assignment: assignment,
                                            library: [sound], isPro: false), .bundled("greet_classic"))
    }

    func testDeletedCustomFallsBackToSet() {
        let assignment = SoundAssignment(start: .custom(id), end: nil)
        XCTAssertEqual(SoundResolver.source(for: .start, settings: settings(.autumn), assignment: assignment,
                                            library: [], isPro: true), .bundled("greet_autumn"))
    }

    func testTrimNeverExceedsTenSeconds() {
        XCTAssertEqual(SoundTrim.selection(start: 0, total: 8), .init(start: 0, length: 8))
        XCTAssertEqual(SoundTrim.selection(start: 5, total: 8), .init(start: 0, length: 8))
        XCTAssertEqual(SoundTrim.selection(start: 0, total: 60), .init(start: 0, length: 10))
        XCTAssertEqual(SoundTrim.selection(start: 20, total: 60), .init(start: 20, length: 10))
        XCTAssertEqual(SoundTrim.selection(start: 55, total: 60), .init(start: 50, length: 10))
        XCTAssertEqual(SoundTrim.selection(start: -3, total: 60), .init(start: 0, length: 10))
        XCTAssertEqual(SoundTrim.selection(start: .nan, total: .nan), .init(start: 0, length: 0))
    }

    func testTrimClock() {
        XCTAssertEqual(SoundTrim.clock(0), "0:00")
        XCTAssertEqual(SoundTrim.clock(65), "1:05")
    }

    func testAssignmentAndLibraryRoundTrip() {
        let suite = "test.sounds.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SharedStore(defaults: defaults)
        XCTAssertEqual(store.soundAssignment, SoundAssignment())
        XCTAssertTrue(store.customSounds.isEmpty)
        store.customSounds = [sound]
        store.soundAssignment = SoundAssignment(start: .custom(id), end: .set(.night))
        XCTAssertEqual(store.customSounds, [sound])
        XCTAssertEqual(store.soundAssignment, SoundAssignment(start: .custom(id), end: .set(.night)))
    }

    /// Die Dateien aus make_sounds.py müssen wirklich im App-Bundle liegen.
    func testEveryBuiltInSetIsInTheBundle() {
        for set in SoundSet.allCases {
            for name in [set.greetingFile, set.arrivalFile] {
                let url = Bundle.main.url(forResource: name, withExtension: "wav")
                    ?? Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Sounds")
                XCTAssertNotNil(url, "\(name).wav fehlt im Bundle")
            }
        }
    }

    func testOnlyOneFreeSetEvenWithNewSets() {
        XCTAssertEqual(SoundSet.allCases.count, 6)
        XCTAssertEqual(SoundSet.allCases.filter(\.isFree), [.classic])
    }
}

// MARK: - Demo (Screenshots)

final class DemoDataTests: XCTestCase {
    private var berlin: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }

    func testDemoClockIs941() {
        let parts = berlin.dateComponents([.hour, .minute, .year], from: DemoClock.date(calendar: berlin))
        XCTAssertEqual(parts.hour, 9)
        XCTAssertEqual(parts.minute, 41)
        XCTAssertEqual(parts.year, 2026)
    }

    func testScreenshotTripsAreInDaylightAndBeforeNow() {
        let now = DemoClock.date(calendar: berlin)
        let trips = DemoData.todayTrips(now: now, calendar: berlin)
        XCTAssertEqual(trips.count, 3)
        for trip in trips {
            let hour = berlin.component(.hour, from: trip.start)
            XCTAssertGreaterThanOrEqual(hour, 6, "keine Fahrten mitten in der Nacht")
            XCTAssertLessThanOrEqual(trip.end!, now)
            XCTAssertTrue(berlin.isDate(trip.start, inSameDayAs: now))
        }
    }

    func testEarlyRealClockStillStaysWithinToday() {
        let now = berlin.date(from: DateComponents(year: 2026, month: 6, day: 9, hour: 3, minute: 0))!
        let trips = DemoData.todayTrips(now: now, calendar: berlin)
        XCTAssertEqual(trips.count, 3)
        for trip in trips {
            XCTAssertTrue(berlin.isDate(trip.start, inSameDayAs: now))
            XCTAssertLessThanOrEqual(trip.end!, now)
        }
    }

    func testPlaceholderPhotoIsDrawnWithoutResources() {
        let image = DemoPhoto.placeholder(index: 1)
        XCTAssertEqual(image.size.width, 900)
        XCTAssertNotNil(DemoPhoto.jpeg(index: 2))
    }
}
