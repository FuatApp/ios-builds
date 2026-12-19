import XCTest
@testable import Abfahrt

/// Widget-Studio: Persistenz der Entwürfe, Pro-Grenze, Zuschnitt, Cockpit-Seiten, Inhalte.
final class WidgetDesignTests: XCTestCase {

    private var defaults: UserDefaults!
    private var store: SharedStore!
    private let suite = "test.widgetdesign"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = SharedStore(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    // MARK: Persistenz

    func testEmptyStoreGivesFreeDefaults() {
        for kind in WidgetKind.all {
            let design = store.designBook.design(for: kind)
            XCTAssertTrue(design.face.isFree, kind)
            XCTAssertTrue(design.accent.isFree, kind)
            XCTAssertTrue(design.tone.isFree, kind)
            XCTAssertNil(design.photoFile, kind)
        }
        XCTAssertEqual(store.designBook.cockpitKinds, WidgetKind.all)
    }

    func testDesignRoundTripThroughAppGroupStore() {
        var book = store.designBook
        book.designs[WidgetKind.clock] = WidgetDesign(face: .nixie, accent: .ice, tone: .midnight,
                                                      photoFile: "bg-a.jpg", dim: 0.5, showsInfoOnPhoto: true)
        book.cockpit = [WidgetKind.weather, WidgetKind.clock]
        store.designBook = book

        let reopened = SharedStore(defaults: defaults).designBook
        XCTAssertEqual(reopened, book)
        XCTAssertEqual(reopened.design(for: WidgetKind.clock).face, .nixie)
        XCTAssertEqual(reopened.cockpitKinds, [WidgetKind.weather, WidgetKind.clock])
    }

    func testUnknownValuesFromNewerVersionDoNotDropTheDesign() throws {
        let json = #"{"designs":{"DashClock":{"face":"hologram","accent":"ice","dim":0.4,"future":1}},"cockpit":["DashClock","Nope","DashClock"]}"#
        let book = try JSONDecoder().decode(WidgetDesignBook.self, from: Data(json.utf8))
        let design = book.design(for: WidgetKind.clock)
        XCTAssertEqual(design.face, WidgetDesign().face)
        XCTAssertEqual(design.accent, .ice)
        XCTAssertEqual(design.dim, 0.4, accuracy: 0.0001)
        XCTAssertEqual(book.cockpitKinds, [WidgetKind.clock])
    }

    func testCorruptDataFallsBackToEmptyBook() {
        defaults.set(Data("kaputt".utf8), forKey: "widgetDesigns")
        XCTAssertEqual(store.designBook, WidgetDesignBook())
    }

    func testReferencedBackgroundsProtectOnlyUsedFiles() {
        let book = WidgetDesignBook(designs: [
            WidgetKind.clock: WidgetDesign(photoFile: "bg-a.jpg"),
            WidgetKind.trips: WidgetDesign(photoFile: "bg-a.jpg"),
            WidgetKind.weather: WidgetDesign(),
        ])
        XCTAssertEqual(book.referencedBackgrounds, ["bg-a.jpg"])
    }

    // MARK: Pro-Grenze

    func testExactlyTwoFreeFaces() {
        XCTAssertGreaterThanOrEqual(WidgetFace.allCases.count, 6)
        XCTAssertEqual(WidgetFace.allCases.filter(\.isFree), [.gauge, .mono])
    }

    func testFreeTierCanSaveFreeOptionsOnFreeWidgets() {
        for kind in [WidgetKind.clock, WidgetKind.parking] {
            XCTAssertTrue(DesignGate.isAllowed(WidgetDesign(face: .gauge, accent: .ink, tone: .black),
                                               kind: kind, isPro: false))
        }
        XCTAssertTrue(DesignGate.isAllowed(.initial(for: WidgetKind.photo), kind: WidgetKind.photo, isPro: false))
    }

    func testFreeTierCannotSaveAnyProOption() {
        let kind = WidgetKind.clock
        let cases: [WidgetDesign] = [
            WidgetDesign(face: .nixie),
            WidgetDesign(face: .gauge, accent: .ice),
            WidgetDesign(face: .gauge, tone: .midnight),
            WidgetDesign(face: .gauge, photoFile: "bg-a.jpg"),
        ]
        for design in cases {
            XCTAssertFalse(DesignGate.isAllowed(design, kind: kind, isPro: false))
            XCTAssertTrue(DesignGate.isAllowed(design, kind: kind, isPro: true))
        }
    }

    func testProWidgetsAndPhotoClockStayProEvenWithFreeLook() {
        XCTAssertFalse(DesignGate.isAllowed(WidgetDesign(face: .gauge), kind: WidgetKind.trips, isPro: false))
        XCTAssertFalse(DesignGate.isAllowed(WidgetDesign(face: .gauge), kind: WidgetKind.weather, isPro: false))
        XCTAssertFalse(DesignGate.isAllowed(WidgetDesign(face: .gauge), kind: WidgetKind.countdown, isPro: false))
        XCTAssertFalse(DesignGate.isAllowed(WidgetDesign(face: .mono, showsInfoOnPhoto: true),
                                            kind: WidgetKind.photo, isPro: false))
    }

    func testExpiredProFallsBackInWidgetButKeepsSavedDesign() {
        let saved = WidgetDesign(face: .flip, accent: .signal, tone: .oxblood, photoFile: "bg-a.jpg",
                                 dim: 0.6, showsInfoOnPhoto: true)
        var book = store.designBook
        book.designs[WidgetKind.parking] = saved
        store.designBook = book

        store.isPro = false
        let shown = store.resolvedDesign(kind: WidgetKind.parking)
        XCTAssertTrue(shown.face.isFree)
        XCTAssertEqual(shown.accent, .amber)
        XCTAssertEqual(shown.tone, .anthracite)
        XCTAssertNil(shown.photoFile)
        XCTAssertFalse(shown.showsInfoOnPhoto)
        XCTAssertTrue(DesignGate.isAllowed(shown, kind: WidgetKind.parking, isPro: false),
                      "Der Rückfall selbst muss gratis erlaubt sein")

        XCTAssertEqual(store.designBook.design(for: WidgetKind.parking), saved)
        store.isPro = true
        XCTAssertEqual(store.resolvedDesign(kind: WidgetKind.parking), saved)
    }

    // MARK: Lesbarkeit

    func testEveryAccentIsReadableOnEveryTone() {
        func channel(_ v: Int) -> Double {
            let c = Double(v) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        func luminance(_ c: (r: Int, g: Int, b: Int)) -> Double {
            0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
        }
        for accent in DashAccent.allCases {
            for tone in BackgroundTone.allCases {
                let ratio = (luminance(accent.rgb) + 0.05) / (luminance(tone.rgb) + 0.05)
                XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(accent) auf \(tone)")
            }
        }
    }

    func testDimNeverDropsBelowReadableWhenTextIsOnPhoto() {
        var design = WidgetDesign(dim: 0)
        XCTAssertEqual(design.effectiveDim(hasTextOnPhoto: true), WidgetDesign.minDimUnderText, accuracy: 0.0001)
        XCTAssertEqual(design.effectiveDim(hasTextOnPhoto: false), 0, accuracy: 0.0001)
        design.dim = 5
        XCTAssertEqual(design.effectiveDim(hasTextOnPhoto: false), WidgetDesign.maxDim, accuracy: 0.0001)
    }

    // MARK: Zuschnitt

    func testCropWithoutZoomTakesCenteredSquare() {
        let rect = PhotoCrop.pixelRect(image: CGSize(width: 1600, height: 900), viewport: 300, zoom: 1, offset: .zero)
        XCTAssertEqual(rect, CGRect(x: 350, y: 0, width: 900, height: 900))
    }

    func testCropFollowsDragAndStaysInsideImage() {
        let image = CGSize(width: 1600, height: 900)
        // Bild ganz nach rechts gezogen: sichtbar ist der linke Rand.
        let left = PhotoCrop.pixelRect(image: image, viewport: 300, zoom: 1, offset: CGSize(width: 10_000, height: 0))
        XCTAssertEqual(left.minX, 0, accuracy: 1)
        // Ganz nach links gezogen: sichtbar ist der rechte Rand.
        let right = PhotoCrop.pixelRect(image: image, viewport: 300, zoom: 1, offset: CGSize(width: -10_000, height: 0))
        XCTAssertEqual(right.maxX, 1600, accuracy: 1)
    }

    func testCropZoomShrinksVisibleSquare() {
        let rect = PhotoCrop.pixelRect(image: CGSize(width: 1000, height: 1000), viewport: 300, zoom: 2, offset: .zero)
        XCTAssertEqual(rect, CGRect(x: 250, y: 250, width: 500, height: 500))
    }

    func testClampedOffsetAllowsNoEmptyAreaAtNoZoomOnSquare() {
        let clamped = PhotoCrop.clampedOffset(CGSize(width: 50, height: -50),
                                              image: CGSize(width: 800, height: 800), viewport: 300, zoom: 1)
        XCTAssertEqual(clamped, .zero)
    }

    // MARK: Cockpit

    func testCockpitPagesKeepOrderAndSize() {
        XCTAssertEqual(CockpitGeometry.pages(of: []), [])
        XCTAssertEqual(CockpitGeometry.pages(of: ["a", "b", "c"]), [["a", "b"], ["c"]])
    }

    func testTilesFitTheModelledDisplay() {
        let row = CockpitGeometry.tile * CGFloat(CockpitGeometry.perPage)
            + CockpitGeometry.gap * CGFloat(CockpitGeometry.perPage - 1)
        XCTAssertLessThanOrEqual(row, CockpitGeometry.displayWidth)
        XCTAssertLessThanOrEqual(CockpitGeometry.tile, CockpitGeometry.displayHeight)
    }

    // MARK: Inhalte

    func testElapsedUsesOnlyDigitsAndColon() {
        XCTAssertEqual(FaceContent.elapsed(47 * 60).value, "47")
        XCTAssertEqual(FaceContent.elapsed(125 * 60).value, "2:05")
        XCTAssertEqual(FaceContent.elapsed(72 * 3_600).value, "3")
        XCTAssertEqual(FaceContent.elapsed(-5).value, "0")
    }

    func testClockHandsPointWhereAClockPoints() {
        XCTAssertEqual(ClockHands(hour: 12, minute: 0).hourAngle, -90, accuracy: 0.001)
        XCTAssertEqual(ClockHands(hour: 15, minute: 0).hourAngle, 0, accuracy: 0.001)
        XCTAssertEqual(ClockHands(hour: 18, minute: 30).minuteAngle, 90, accuracy: 0.001)
        XCTAssertEqual(ClockHands(hour: 18, minute: 30).hourAngle, 105, accuracy: 0.001)
    }

    func testWeatherAlwaysCarriesAttributionOnEveryFace() {
        let snapshot = WeatherSnapshot(temperatureCelsius: 14, symbolName: "cloud", conditionText: "x",
                                       fetchedAt: Date(), coordinate: Coordinate(latitude: 1, longitude: 2))
        XCTAssertEqual(FaceContent.weather(snapshot: snapshot, now: Date()).footnote, FaceContent.weatherMark)
    }

    func testMissingDataGivesPlaceholderNotFakeValues() {
        XCTAssertTrue(FaceContent.parking(spot: nil, now: Date()).isPlaceholder)
        XCTAssertTrue(FaceContent.weather(snapshot: nil, now: Date()).isPlaceholder)
        XCTAssertTrue(FaceContent.countdown(nil, now: Date()).isPlaceholder)
        let unsaved = ParkSpot(parkedAt: Date(), coordinate: nil, placeName: nil, accuracyMeters: nil)
        XCTAssertTrue(FaceContent.parking(spot: unsaved, now: Date()).isPlaceholder)
    }

    func testAllDigitsAndClockCharactersHaveSegments() {
        for character in "0123456789-°" {
            XCTAssertNotNil(SevenSegment.segments(for: character), String(character))
        }
        XCTAssertEqual(SevenSegment.segments(for: "8")?.count, 7)
        XCTAssertEqual(SevenSegment.segments(for: "1"), [.b, .c])
        XCTAssertNil(SevenSegment.segments(for: "Q"))
    }

    func testFlapRowFillsAndTruncatesToCellCount() {
        XCTAssertEqual(FaceCells.fitted("ab", cells: 4), ["A", "B", " ", " "])
        XCTAssertEqual(FaceCells.fitted("abcdef", cells: 3), ["A", "B", "C"])
    }
}
