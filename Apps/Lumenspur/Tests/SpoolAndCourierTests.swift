import CoreGraphics
import LumenCore
import XCTest

/// Zwischenstände für den Clip (begrenzter Vorrat) und Ablage in „Fotos“ über eine Attrappe.
final class SpoolAndCourierTests: XCTestCase {
    private func scratch(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
    }

    private func tinyImage(_ shade: UInt8) -> CGImage {
        let size = PlateSize(width: 18, height: 32)
        let bytes = [UInt8](repeating: shade, count: size.pixelCount * 4)
        let data = Data(bytes) as CFData
        return CGImage(width: 18, height: 32, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 72,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: CGDataProvider(data: data)!, decode: nil, shouldInterpolate: false,
                       intent: .defaultIntent)!
    }

    func testSpoolStaysBoundedAndOnlyRendersWhatItKeeps() throws {
        let spool = try TimelapseSpool(folder: scratch("spool"), capacity: 40)
        var renders = 0
        for i in 0 ..< 2_000 {
            try spool.offer(at: Double(i)) {
                renders += 1
                return self.tinyImage(UInt8(i % 255))
            }
        }
        XCTAssertLessThanOrEqual(spool.keptCount, 40)
        XCTAssertGreaterThanOrEqual(spool.keptCount, 20)
        XCTAssertLessThan(renders, 200, "nur genommene Angebote werden gerechnet")
        let files = try FileManager.default.contentsOfDirectory(atPath: spool.folder.path)
        XCTAssertEqual(files.count, spool.keptCount, "verworfene Zwischenbilder sind gelöscht")
        spool.discard()
        XCTAssertFalse(FileManager.default.fileExists(atPath: spool.folder.path))
    }

    func testStepsKeepTheirTimeAndSkipEverySecondFrame() throws {
        let spool = try TimelapseSpool(folder: scratch("stride"), capacity: 8, firstStride: 2)
        for i in 0 ..< 40 { try spool.offer(at: Double(i)) { self.tinyImage(9) } }
        XCTAssertLessThanOrEqual(spool.keptCount, 8)
        XCTAssertEqual(spool.steps.first?.seconds, 0)
        let times = spool.steps.map(\.seconds)
        XCTAssertEqual(times, times.sorted())
        XCTAssertGreaterThanOrEqual(times.last ?? 0, 24)
        spool.discard()
    }

    // MARK: Ablage

    final class FakeLibrary: LibraryPort {
        var allowed = LibraryClearance.granted
        var failures: [Int] = []
        var deposited: [URL] = []

        func clearance() async -> LibraryClearance { allowed }

        func deposit(_ file: URL, kind: DepositKind) async throws {
            if !failures.isEmpty {
                throw NSError(domain: "PHPhotosErrorDomain", code: failures.removeFirst())
            }
            deposited.append(file)
        }
    }

    private func sampleFile(_ ext: String) throws -> URL {
        let url = scratch("still").appendingPathExtension(ext)
        try StillEncoder.writeJPEG(tinyImage(200), to: url)
        return url
    }

    func testDeliversWhenAllowed() async throws {
        let library = FakeLibrary()
        let courier = AlbumCourier(port: library, freeSpace: { 10_000_000_000 }, jpegFallback: { $0 })
        let file = try sampleFile("jpg")
        let result = await courier.deliver(file, kind: .still)
        XCTAssertNoThrow(try result.get())
        XCTAssertEqual(library.deposited, [file])
    }

    func testDeniedAccessIsReportedAndFileKept() async throws {
        let library = FakeLibrary()
        library.allowed = .denied
        let courier = AlbumCourier(port: library, freeSpace: { 10_000_000_000 }, jpegFallback: { $0 })
        let file = try sampleFile("jpg")
        let result = await courier.deliver(file, kind: .still)
        XCTAssertEqual(result.failureValue, .noAccess)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "Datei bleibt für den nächsten Versuch")
    }

    func testLowSpaceStopsBeforeTheLibrary() async throws {
        let library = FakeLibrary()
        let courier = AlbumCourier(port: library, freeSpace: { 5_000_000 }, jpegFallback: { $0 })
        let result = await courier.deliver(try sampleFile("jpg"), kind: .still)
        guard case .lowSpace = result.failureValue else { return XCTFail("lowSpace erwartet: \(result)") }
        XCTAssertTrue(library.deposited.isEmpty)
    }

    func testMissingFileIsReported() async {
        let courier = AlbumCourier(port: FakeLibrary(), freeSpace: { nil }, jpegFallback: { $0 })
        let result = await courier.deliver(scratch("nothing").appendingPathExtension("jpg"), kind: .still)
        XCTAssertEqual(result.failureValue, .fileMissing)
    }

    func testInvalidResourceRetriesAsJPEG() async throws {
        let library = FakeLibrary()
        library.failures = [AlbumCourier.invalidResourceCode]
        let heic = try sampleFile("heic")
        var converted: URL?
        let courier = AlbumCourier(port: library, freeSpace: { 10_000_000_000 }, jpegFallback: { source in
            let twin = source.deletingPathExtension().appendingPathExtension("jpg")
            try FileManager.default.copyItem(at: source, to: twin)
            converted = twin
            return twin
        })
        let result = await courier.deliver(heic, kind: .still)
        XCTAssertNoThrow(try result.get())
        XCTAssertEqual(library.deposited, [try XCTUnwrap(converted)])
    }

    func testOtherRefusalIsVisibleAndRetryWorks() async throws {
        let library = FakeLibrary()
        library.failures = [3311]
        let courier = AlbumCourier(port: library, freeSpace: { 10_000_000_000 }, jpegFallback: { $0 })
        let file = try sampleFile("jpg")
        let first = await courier.deliver(file, kind: .still)
        XCTAssertEqual(first.failureValue, .refused(code: 3311))
        let second = await courier.deliver(file, kind: .still)
        XCTAssertNoThrow(try second.get())
    }
}

extension Result {
    var failureValue: Failure? {
        if case .failure(let value) = self { return value }
        return nil
    }
}
