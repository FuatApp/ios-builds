import XCTest
@testable import Abfahrt

final class CountdownTests: XCTestCase {

    private func calendar(_ zone: String) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        return c
    }

    private func date(_ cal: Calendar, _ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func testSameDayIsZero() {
        let cal = calendar("Europe/Berlin")
        let c = Countdown(title: "TÜV", date: date(cal, 2026, 10, 20, 8))
        XCTAssertEqual(c.daysLeft(from: date(cal, 2026, 10, 20, 23, 59), calendar: cal), 0)
    }

    func testTomorrowIsOneEvenShortlyBeforeMidnight() {
        let cal = calendar("Europe/Berlin")
        let c = Countdown(title: "Urlaub", date: date(cal, 2026, 10, 21, 0, 1))
        XCTAssertEqual(c.daysLeft(from: date(cal, 2026, 10, 20, 23, 59), calendar: cal), 1)
    }

    func testPastIsNegative() {
        let cal = calendar("Europe/Berlin")
        let c = Countdown(title: "x", date: date(cal, 2026, 10, 18, 12))
        XCTAssertEqual(c.daysLeft(from: date(cal, 2026, 10, 20, 6), calendar: cal), -2)
    }

    func testAcrossDaylightSavingChangeCountsWholeDays() {
        // Europa stellt am 25.10.2026 auf Winterzeit um (dieser Tag hat 25 Stunden).
        let cal = calendar("Europe/Berlin")
        let c = Countdown(title: "x", date: date(cal, 2026, 10, 27, 0, 30))
        XCTAssertEqual(c.daysLeft(from: date(cal, 2026, 10, 24, 23, 0), calendar: cal), 3)
    }

    func testResultDependsOnGivenCalendarZone() {
        // Derselbe Augenblick: in Berlin schon der 21.10., in Los Angeles noch der 20.10.
        let berlin = calendar("Europe/Berlin")
        let la = calendar("America/Los_Angeles")
        let target = date(berlin, 2026, 10, 22, 12)
        let now = date(berlin, 2026, 10, 21, 1, 0)
        let c = Countdown(title: "x", date: target)
        XCTAssertEqual(c.daysLeft(from: now, calendar: berlin), 1)
        XCTAssertEqual(c.daysLeft(from: now, calendar: la), 2)
    }

    func testCodableRoundtrip() throws {
        let c = Countdown(title: "Italien", date: Date(timeIntervalSince1970: 1_800_000_000))
        let back = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(c))
        XCTAssertEqual(back, c)
    }
}

final class PhotoFilesTests: XCTestCase {

    func testSingleOrNoPhotoAlwaysIndexZero() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(PhotoFiles.index(at: now, count: 0, rotationMinutes: 60), 0)
        XCTAssertEqual(PhotoFiles.index(at: now, count: 1, rotationMinutes: 60), 0)
    }

    func testInvalidIntervalFallsBackToZero() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(PhotoFiles.index(at: now, count: 5, rotationMinutes: 0), 0)
        XCTAssertEqual(PhotoFiles.index(at: now, count: 5, rotationMinutes: -10), 0)
    }

    func testRotatesEverySlotAndWrapsAround() {
        // Slot 100 (3600 s je Slot); 100 mod 3 = 1
        let base = Date(timeIntervalSince1970: 3_600 * 100)
        XCTAssertEqual(PhotoFiles.index(at: base, count: 3, rotationMinutes: 60), 1)
        XCTAssertEqual(PhotoFiles.index(at: base.addingTimeInterval(3_599), count: 3, rotationMinutes: 60), 1)
        XCTAssertEqual(PhotoFiles.index(at: base.addingTimeInterval(3_600), count: 3, rotationMinutes: 60), 2)
        XCTAssertEqual(PhotoFiles.index(at: base.addingTimeInterval(7_200), count: 3, rotationMinutes: 60), 0)
    }

    func testIndexAlwaysWithinRange() {
        for count in 2...12 {
            for step in 0..<200 {
                let d = Date(timeIntervalSince1970: Double(step) * 1_234)
                let i = PhotoFiles.index(at: d, count: count, rotationMinutes: 15)
                XCTAssertTrue((0..<count).contains(i), "count \(count) step \(step) -> \(i)")
            }
        }
    }

    func testDatesBeforeEpochStayInRange() {
        let d = Date(timeIntervalSince1970: -50_000)
        let i = PhotoFiles.index(at: d, count: 4, rotationMinutes: 60)
        XCTAssertTrue((0..<4).contains(i))
    }

    func testLimits() {
        XCTAssertEqual(PhotoFiles.freeLimit, 1)
        XCTAssertGreaterThan(PhotoFiles.proLimit, PhotoFiles.freeLimit)
    }
}

final class CoordinateTests: XCTestCase {

    func testRoundsToTwoDecimals() {
        let c = Coordinate(latitude: 52.52437, longitude: 13.41053).rounded
        XCTAssertEqual(c.latitude, 52.52, accuracy: 1e-9)
        XCTAssertEqual(c.longitude, 13.41, accuracy: 1e-9)
    }

    func testRoundsUp() {
        let c = Coordinate(latitude: 48.1678, longitude: 11.5789).rounded
        XCTAssertEqual(c.latitude, 48.17, accuracy: 1e-9)
        XCTAssertEqual(c.longitude, 11.58, accuracy: 1e-9)
    }

    func testNegativeValues() {
        let c = Coordinate(latitude: -33.8688, longitude: -70.6693).rounded
        XCTAssertEqual(c.latitude, -33.87, accuracy: 1e-9)
        XCTAssertEqual(c.longitude, -70.67, accuracy: 1e-9)
    }

    func testRoundingIsIdempotent() {
        let once = Coordinate(latitude: 52.52437, longitude: 13.41053).rounded
        XCTAssertEqual(once.rounded, once)
    }
}

final class MiscModelTests: XCTestCase {

    func testWeatherStaleAfterThreeHours() {
        let fetched = Date(timeIntervalSince1970: 1_800_000_000)
        let w = WeatherSnapshot(temperatureCelsius: 12, symbolName: "cloud", conditionText: "Cloudy",
                                fetchedAt: fetched, coordinate: Coordinate(latitude: 1, longitude: 2))
        XCTAssertFalse(w.isStale(at: fetched.addingTimeInterval(3 * 3_600)))
        XCTAssertTrue(w.isStale(at: fetched.addingTimeInterval(3 * 3_600 + 1)))
    }

    func testParkSpotNeedsLocationWithoutCoordinate() {
        let d = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(ParkSpot(parkedAt: d).needsLocation)
        XCTAssertFalse(ParkSpot(parkedAt: d, coordinate: Coordinate(latitude: 1, longitude: 2)).needsLocation)
    }

    func testOnlyClassicSoundSetIsFree() {
        XCTAssertEqual(SoundSet.allCases.filter(\.isFree), [.classic])
    }

    func testEverySoundSetHasFileNames() {
        for set in SoundSet.allCases {
            XCTAssertFalse(set.greetingFile.isEmpty)
            XCTAssertFalse(set.arrivalFile.isEmpty)
        }
    }

    func testFreeWidgetsAreSubsetOfAllAndKindsUnique() {
        XCTAssertTrue(WidgetKind.free.isSubset(of: Set(WidgetKind.all)))
        XCTAssertEqual(Set(WidgetKind.all).count, WidgetKind.all.count)
        XCTAssertLessThan(WidgetKind.free.count, WidgetKind.all.count, "Pro muss etwas freischalten")
    }

    func testSettingsDefaults() {
        let s = Settings()
        XCTAssertEqual(s.clockStyle, .system)
        XCTAssertFalse(s.greetingSoundOn)
        XCTAssertFalse(s.arrivalSoundOn)
        XCTAssertEqual(s.soundSet, .classic)
        XCTAssertTrue(s.liveActivityOn)
        XCTAssertGreaterThan(s.photoRotationMinutes, 0)
    }

    func testLaunchFlagsAreOffInUnitTests() {
        XCTAssertFalse(LaunchFlags.uiTesting)
        XCTAssertFalse(LaunchFlags.screenshots)
    }
}

final class SharedStoreTests: XCTestCase {

    private var suite = ""
    private var defaults: UserDefaults!
    private var store: SharedStore!

    override func setUp() {
        super.setUp()
        suite = "de.appsjedewoche.abfahrt.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = SharedStore(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        defaults = nil
        store = nil
        super.tearDown()
    }

    private let d0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testEmptyStoreDefaults() {
        XCTAssertNil(store.parkSpot)
        XCTAssertNil(store.weather)
        XCTAssertNil(store.lastLocation)
        XCTAssertNil(store.countdown)
        XCTAssertEqual(store.tripLog, TripLog())
        XCTAssertEqual(store.settings, Settings())
        XCTAssertFalse(store.isPro)
        XCTAssertTrue(store.photoFiles.isEmpty)
        XCTAssertNil(store.widgetSeen(kind: WidgetKind.clock))
    }

    func testParkSpotRoundtripAndRemoval() {
        let spot = ParkSpot(parkedAt: d0, coordinate: Coordinate(latitude: 52.5, longitude: 13.4),
                            placeName: "Hauptstrasse", accuracyMeters: 12)
        store.parkSpot = spot
        XCTAssertEqual(store.parkSpot, spot)
        store.parkSpot = nil
        XCTAssertNil(store.parkSpot)
    }

    func testTripLogRoundtrip() {
        var log = TripLog()
        log.begin(at: d0, source: .shortcut)
        _ = log.end(at: d0.addingTimeInterval(900))
        store.tripLog = log
        XCTAssertEqual(store.tripLog, log)
    }

    func testWeatherRoundtrip() {
        let w = WeatherSnapshot(temperatureCelsius: 7.5, symbolName: "cloud.rain", conditionText: "Light rain",
                                fetchedAt: d0, coordinate: Coordinate(latitude: 52.52, longitude: 13.41))
        store.weather = w
        XCTAssertEqual(store.weather, w)
    }

    func testLastLocationIsStoredRounded() {
        store.lastLocation = Coordinate(latitude: 52.52437, longitude: 13.41053)
        XCTAssertEqual(store.lastLocation, Coordinate(latitude: 52.52, longitude: 13.41))
    }

    func testCountdownRoundtrip() {
        let c = Countdown(title: "Urlaub", date: d0)
        store.countdown = c
        XCTAssertEqual(store.countdown, c)
    }

    func testSettingsRoundtrip() {
        var s = Settings()
        s.clockStyle = .h12
        s.greetingSoundOn = true
        s.soundSet = .winter
        s.liveActivityOn = false
        s.photoRotationMinutes = 15
        store.settings = s
        XCTAssertEqual(store.settings, s)
    }

    func testProFlagAndPhotoFiles() {
        store.isPro = true
        store.photoFiles = ["a.jpg", "b.jpg"]
        XCTAssertTrue(store.isPro)
        XCTAssertEqual(store.photoFiles, ["a.jpg", "b.jpg"])
        store.isPro = false
        XCTAssertFalse(store.isPro)
    }

    func testWidgetSeenPerKind() {
        store.markWidgetSeen(kind: WidgetKind.clock, at: d0)
        store.markWidgetSeen(kind: WidgetKind.parking, at: d0.addingTimeInterval(60))
        XCTAssertEqual(store.widgetSeen(kind: WidgetKind.clock), d0)
        XCTAssertEqual(store.widgetSeen(kind: WidgetKind.parking), d0.addingTimeInterval(60))
        XCTAssertNil(store.widgetSeen(kind: WidgetKind.weather))
        store.markWidgetSeen(kind: WidgetKind.clock, at: d0.addingTimeInterval(120))
        XCTAssertEqual(store.widgetSeen(kind: WidgetKind.clock), d0.addingTimeInterval(120))
    }

    func testCorruptDataFallsBackToDefaults() {
        defaults.set(Data("kein json".utf8), forKey: "tripLog")
        defaults.set(Data("kein json".utf8), forKey: "settings")
        XCTAssertEqual(store.tripLog, TripLog())
        XCTAssertEqual(store.settings, Settings())
    }

    func testTwoStoresOnSameSuiteShareData() {
        store.isPro = true
        store.countdown = Countdown(title: "x", date: d0)
        let other = SharedStore(defaults: UserDefaults(suiteName: suite)!)
        XCTAssertTrue(other.isPro)
        XCTAssertEqual(other.countdown?.title, "x")
    }
}
