import AVFoundation
import LumenCore
import UIKit
import XCTest
@testable import Lumenspur

/// Clip „So entstand es“ mit selbst erzeugten Bildfolgen: Takt, Bildinhalt, Beschriftung, Datei, Abbruch.
final class StoryClipTests: XCTestCase {
    private let canvas = PlateSize(width: 270, height: 480)

    private func scratch(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
    }

    /// Schwarzes Bild, von unten bis `fill` (0 … 1) gleichmäßig hell: so wächst „Licht“ messbar.
    private func column(_ fill: Double, width: Int = 270, height: Int = 480, shade: CGFloat = 0.5) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(srgbRed: shade, green: shade, blue: shade, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: Int(Double(height) * fill)))
        return context.makeImage()!
    }

    /// RGBA-Werte eines Bildes (0 … 255).
    private func pixels(_ image: CGImage) -> (bytes: [UInt8], width: Int, height: Int) {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        bytes.withUnsafeMutableBytes { raw in
            let context = CGContext(data: raw.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                                    bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return (bytes, image.width, image.height)
    }

    /// Mittlere Helligkeit eines Bereichs, Koordinaten von oben links, 0 … 1.
    private func brightness(_ image: CGImage, x: ClosedRange<Double> = 0 ... 1, y: ClosedRange<Double> = 0 ... 1) -> Double {
        let (bytes, w, h) = pixels(image)
        var sum = 0.0
        var count = 0.0
        for row in Int(y.lowerBound * Double(h)) ..< Int(y.upperBound * Double(h)) {
            for col in Int(x.lowerBound * Double(w)) ..< Int(x.upperBound * Double(w)) {
                let at = (row * w + col) * 4
                sum += Double(bytes[at]) + Double(bytes[at + 1]) + Double(bytes[at + 2])
                count += 3
            }
        }
        return sum / max(count, 1)
    }

    /// 20 Schritte wachsen, 20 Schritte Pause, 20 Schritte wachsen.
    private func spoolWithPause() throws -> TimelapseSpool {
        let spool = try TimelapseSpool(folder: scratch("story"), capacity: 80)
        for i in 0 ..< 60 {
            let grown = min(i, 19) + max(i - 40, 0)
            try spool.offer(at: Double(i + 1) / 4) { self.column(Double(grown) / 40) }
        }
        return spool
    }

    private func recipe(caption: StoryCaption? = nil) -> StoryRecipe {
        var plan = StoryRecipe(motion: 4.5, hold: 1.5, caption: caption)
        plan.canvas = canvas
        return plan
    }

    private func caption(signature: String?) -> StoryCaption {
        StoryCaption(clock: ClockText.span, closing: "Ein Foto aus 15 Sekunden", signature: signature,
                     clockFont: UIFont.monospacedSystemFont(ofSize: 52, weight: .medium) as CTFont,
                     textFont: UIFont.systemFont(ofSize: 62, weight: .semibold) as CTFont)
    }

    // MARK: Takt

    func testEvenGrowthRunsEvenly() {
        let tempo = StoryTempo(growth: [3, 3, 3, 3])
        for (mark, wanted) in zip(tempo.marks, [0, 0.25, 0.5, 0.75, 1]) { XCTAssertEqual(mark, wanted, accuracy: 1e-9) }
        XCTAssertEqual(StoryTempo(growth: [0, 0]).marks, [0, 0.5, 1], "ohne Veränderung gleichmäßig")
        let half = tempo.spot(at: 0.375)
        XCTAssertEqual(half.lower, 1)
        XCTAssertEqual(half.blend, 0.5, accuracy: 1e-9)
    }

    func testPauseIsShortenedAndFlashDoesNotFreezeTheClip() {
        let pause = StoryTempo(growth: Array(repeating: 1, count: 20) + Array(repeating: 0, count: 20) + Array(repeating: 1, count: 20))
        let share = pause.marks[40] - pause.marks[20]
        XCTAssertLessThan(share, 0.13, "Pause: ein Drittel der Zeit wird auf \(share) gerafft")
        XCTAssertGreaterThan(share, 0.05, "aber nicht übersprungen")
        let flash = StoryTempo(growth: Array(repeating: 0.01, count: 99) + [500])
        XCTAssertLessThan(flash.marks[100] - flash.marks[99], 0.12, "ein einzelner Blitz hält den Clip nicht an")
        for tempo in [pause, flash] {
            XCTAssertEqual(tempo.marks.first, 0)
            XCTAssertEqual(tempo.marks.last, 1)
            XCTAssertEqual(tempo.marks, tempo.marks.sorted(), "läuft nie rückwärts")
        }
    }

    func testTempoSurvivesOddInput() {
        XCTAssertEqual(StoryTempo(growth: []).marks, [0])
        XCTAssertEqual(StoryTempo(growth: []).spot(at: 0.7).lower, 0)
        let odd = StoryTempo(growth: [.nan, -4, .infinity, 2])
        XCTAssertEqual(odd.marks.last, 1)
        XCTAssertEqual(odd.spot(at: 1).lower, 3)
        XCTAssertEqual(odd.spot(at: 1).blend, 1, accuracy: 1e-9)
        XCTAssertEqual(odd.spot(at: -3).lower, 0)
    }

    // MARK: Bilder

    func testLightGrowsStepByStepAndEndsInTheFinishedPhoto() throws {
        let spool = try spoolWithPause()
        defer { spool.discard() }
        let final = column(1)
        let painter = StoryPainter(steps: spool.steps, final: final, look: .neutral, recipe: recipe())
        XCTAssertEqual(painter.recipe.allTicks, 180)
        var levels: [Double] = []
        for tick in stride(from: 0, to: 180, by: 12) { levels.append(brightness(try XCTUnwrap(painter.still(tick: tick)))) }
        for (earlier, later) in zip(levels, levels.dropFirst()) { XCTAssertGreaterThanOrEqual(later, earlier - 0.6, "\(levels)") }
        XCTAssertLessThan(levels[0], 4, "beginnt dunkel")
        let last = try XCTUnwrap(painter.still(tick: 179))
        XCTAssertEqual(brightness(last), brightness(final), accuracy: 1, "endet im fertigen Foto")
    }

    func testSlidersApplyToTheStepsToo() throws {
        let spool = try TimelapseSpool(folder: scratch("look"))
        defer { spool.discard() }
        for i in 0 ..< 4 { try spool.offer(at: Double(i)) { self.column(1, shade: 0.5) } }
        let look = DevelopCurve(gain: 1.5, blackPoint: 0.1)
        let painter = StoryPainter(steps: spool.steps, final: column(1), look: look, recipe: recipe())
        let shown = brightness(try XCTUnwrap(painter.still(tick: 60)))
        let plain = brightness(column(1, shade: 0.5)) / 255
        XCTAssertEqual(shown, Double(look.apply(Float(plain))) * 255, accuracy: 3)
    }

    func testClockRunsAndSignatureOnlyAppearsWhenAsked() throws {
        let spool = try TimelapseSpool(folder: scratch("text"))
        defer { spool.discard() }
        for i in 0 ..< 8 { try spool.offer(at: Double(i * 2)) { self.column(0) } }
        func frame(_ text: StoryCaption?, _ tick: Int) throws -> CGImage {
            try XCTUnwrap(StoryPainter(steps: spool.steps, final: column(0), look: .neutral, recipe: recipe(caption: text)).still(tick: tick))
        }
        // Maße aus StoryPainter: Uhr bei y ≈ 0,15–0,18, Schlusszeile ≈ 0,71–0,75, Schriftzug ≈ 0,77–0,80.
        let clock: ClosedRange<Double> = 0.14 ... 0.19
        let closing: ClosedRange<Double> = 0.70 ... 0.765
        let signature: ClosedRange<Double> = 0.768 ... 0.81
        let running = try frame(caption(signature: "Lumenspur"), 60)
        XCTAssertGreaterThan(brightness(running, y: clock), 2, "Uhr sichtbar")
        XCTAssertLessThan(brightness(running, y: closing), 0.5, "Schlusszeile erst am Ende")
        let signed = try frame(caption(signature: "Lumenspur"), 179)
        XCTAssertLessThan(brightness(signed, y: clock), 0.5, "Uhr am Ende weg")
        XCTAssertGreaterThan(brightness(signed, y: closing), 4)
        XCTAssertGreaterThan(brightness(signed, y: signature), 2, "Gratisversion: Schriftzug")
        let unsigned = try frame(caption(signature: nil), 179)
        XCTAssertGreaterThan(brightness(unsigned, y: closing), 4)
        XCTAssertLessThan(brightness(unsigned, y: signature), 0.5, "Pro: kein Schriftzug")
        XCTAssertLessThan(brightness(try frame(nil, 179)), 0.5, "ohne Beschriftung bleibt nur das Bild")
    }

    func testLandscapeVideoFillsTheStoryInsteadOfBlackBars() throws {
        let spool = try TimelapseSpool(folder: scratch("wide"))
        defer { spool.discard() }
        for i in 0 ..< 3 { try spool.offer(at: Double(i)) { self.column(1, width: 480, height: 270, shade: 0.8) } }
        let painter = StoryPainter(steps: spool.steps, final: column(1, width: 480, height: 270, shade: 0.8), look: .neutral,
                                   recipe: recipe())
        for tick in [30, 179] {
            let image = try XCTUnwrap(painter.still(tick: tick))
            let edge = brightness(image, y: 0 ... 0.2)
            let middle = brightness(image, y: 0.45 ... 0.55)
            XCTAssertGreaterThan(edge, 30, "Rand weich gefüllt")
            XCTAssertLessThan(edge, middle * 0.6, "und deutlich dunkler als das Bild")
        }
    }

    // MARK: Datei

    func testFileIsSixSecondsPortraitAndStepwiseBrighter() async throws {
        let spool = try spoolWithPause()
        defer { spool.discard() }
        let out = scratch("clip").appendingPathExtension("mp4")
        try await StoryClip.write(steps: spool.steps, final: column(1), look: .neutral,
                                  recipe: recipe(caption: caption(signature: "Lumenspur")), to: out)
        defer { try? FileManager.default.removeItem(at: out) }
        let intake = try await ReelIntake.open(out)
        XCTAssertEqual(intake.rawSize, canvas)
        XCTAssertEqual(intake.duration, 6, accuracy: 0.05)
        var count = 0
        while try intake.pull() != nil { count += 1 }
        XCTAssertEqual(count, 180)
    }

    func testReadingAheadStopsAsSoonAsCancelled() throws {
        let spool = try spoolWithPause()
        defer { spool.discard() }
        var asked = 0
        _ = StoryPainter(steps: spool.steps, final: column(1), look: .neutral, recipe: recipe(), cancelled: {
            asked += 1
            return asked > 3
        })
        XCTAssertEqual(asked, 4, "nach dem Abbruch wird kein weiterer der 60 Zwischenstände gelesen")
    }

    func testCancelLeavesNoFile() async throws {
        let spool = try spoolWithPause()
        defer { spool.discard() }
        let out = scratch("cancelled").appendingPathExtension("mp4")
        let steps = spool.steps
        let final = column(1)
        let plan = recipe()
        let job = Task { try await StoryClip.write(steps: steps, final: final, look: .neutral, recipe: plan, to: out) }
        job.cancel()
        do {
            try await job.value
            XCTFail("Abbruch erwartet")
        } catch {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: out.path), "keine angefangene Datei")
    }
}

/// Ablauf in der App: mitgelieferter Clip → Belichtung → Ergebnis → Clip → Galerie. Dazu Aufräumen und Altdaten.
@MainActor
final class ClipFlowTests: XCTestCase {
    private func place(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
    }

    private func exposure(_ mode: ShotMode, spool: URL) async throws -> DevelopSession {
        let url = try XCTUnwrap(DemoGallery.clipURL(mode.demoClip))
        let run = try await ReelProcessor.process(url: url, mode: mode, longEdge: 960, cap: 15, spoolFolder: spool,
                                                  live: { _, _ in }, cancelled: { false })
        return DevelopSession(run: run, mode: mode, origin: .sample, hitFreeLimit: false)
    }

    private func wait(for session: DevelopSession) async throws {
        for _ in 0 ..< 1500 {
            switch session.clipStage {
            case .ready, .failed: return
            default: try await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        XCTFail("Clip wurde nicht fertig")
    }

    func testExposureBecomesAClipThatStaysWithThePicture() async throws {
        let archive = ExposureArchive(folder: place("archive"))
        let spool = place("spool")
        let session = try await exposure(.lightPaint, spool: spool)
        XCTAssertTrue(session.hasClip)
        await session.settle(into: archive)
        await session.settle(into: archive)
        XCTAssertEqual(archive.items.count, 1, "ein zweites settle legt nichts doppelt ab")
        let entry = try XCTUnwrap(session.archived)
        XCTAssertNil(archive.clipURL(entry.id))

        session.startClip(.free) { session.keepClip(in: archive) }
        try await wait(for: session)
        guard case .ready(let file) = session.clipStage else { return XCTFail("\(session.clipStage)") }
        let proof = XCTAttachment(contentsOfFile: file) // zum Ansehen im Testergebnis
        proof.name = "so-entstand-es"
        proof.lifetime = .keepAlways
        add(proof)
        let intake = try await ReelIntake.open(file)
        XCTAssertEqual(intake.rawSize, PlateSize(width: 1080, height: 1920))
        XCTAssertEqual(intake.duration, 6, accuracy: 0.05)
        let kept = try XCTUnwrap(archive.clipURL(entry.id), "Clip liegt in der Galerie")

        // Regler bewegt: alter Clip gilt nicht mehr, die Kopie in der Galerie bleibt.
        session.gain = 2
        XCTAssertEqual(session.clipStage, .idle)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: kept.path))

        // Schließen mitten im Rechnen: Zwischenstände weg, nichts bleibt liegen.
        session.startClip(.taster) { XCTFail("abgebrochen, also kein Erfolg") }
        session.close()
        XCTAssertFalse(FileManager.default.fileExists(atPath: spool.path))
        XCTAssertEqual(session.clipStage, .idle)

        archive.remove(entry)
        XCTAssertFalse(FileManager.default.fileExists(atPath: kept.path), "Löschen nimmt den Clip mit")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: archive.folder.path), [])
    }

    func testBuyingProReplacesTheSignedClipWhenTheTabOpens() async throws {
        let bench = Workbench(boot: BootArgs(["-lumenspurUITest", "-lumenspurPro"]))
        let session = try await exposure(.lightPaint, spool: place("pro"))
        defer { session.close() }
        await session.settle(into: bench.archive)
        // Stand vor dem Kauf: Gratis-Clip ist fertig, der Reiter ist zu.
        session.startClip(.free) { session.keepClip(in: bench.archive) }
        try await wait(for: session)
        XCTAssertTrue(session.clipKept)
        bench.openClip(session)
        XCTAssertEqual(session.clipWish, .free, "ohne Pro bleibt der fertige Clip")
        guard case .ready = session.clipStage else { return XCTFail("\(session.clipStage)") }
        await bench.keyring.refresh()
        XCTAssertTrue(bench.pro)
        bench.openClip(session)
        XCTAssertEqual(session.clipWish?.signed, false, "mit Pro wird ohne Schriftzug neu gerechnet")
        bench.openClip(session)
        try await wait(for: session)
        XCTAssertTrue(session.clipKept)
        let entry = try XCTUnwrap(session.archived)
        let unsigned = try Data(contentsOf: XCTUnwrap(bench.archive.clipURL(entry.id)))

        // Danach ein Clip mit Schriftzug: Er ersetzt den ohne Schriftzug in der Galerie nicht.
        session.startClip(.free) { session.keepClip(in: bench.archive) }
        try await wait(for: session)
        XCTAssertFalse(session.clipKept, "dann behauptet die App auch nicht, er liege in der Galerie")
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(bench.archive.clipURL(entry.id))), unsigned)
    }

    func testBuyingForTheLongClipTurnsItOn() {
        let bench = Workbench(boot: BootArgs(["-lumenspurUITest"]))
        bench.leaflet = .settings
        bench.proChanged(true)
        XCTAssertFalse(bench.knobs.longClip)
        bench.leaflet = .makingOf
        bench.proChanged(false)
        XCTAssertFalse(bench.knobs.longClip)
        bench.proChanged(true)
        XCTAssertTrue(bench.knobs.longClip)
    }

    func testLateImportDoesNotPushAsideWhatIsOpen() throws {
        let bench = Workbench(boot: BootArgs(["-lumenspurUITest"]))
        let copy = place("late").appendingPathExtension("mp4")
        try Data([1]).write(to: copy)
        bench.stage = .finder(.lightPaint)
        bench.runImport(copy, mode: .lightPaint)
        XCTAssertEqual(bench.stage, .finder(.lightPaint))
        XCTAssertNil(bench.progress)
        XCTAssertFalse(bench.knobs.firstImportUsed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path), "die Kopie bleibt nicht liegen")
    }

    // MARK: Lage

    func testAnglesForEveryWayToHoldTheDevice() {
        // Oberfläche dreht mit (iPad): Foto aufrecht, Anzeige gerade.
        let lies: [(Double, QuarterTurn)] = [(90, .clockwise), (0, .none), (180, .half), (270, .counterClockwise)]
        for (angle, turn) in lies {
            XCTAssertEqual(LevelAngles(photo: angle, screen: angle).plateTurn(delivered: 0), turn)
            XCTAssertEqual(LevelAngles.liveOrientation(screen: angle, exposed: angle), .up)
        }
        // iPhone quer auf dem Stativ, Oberfläche bleibt hochkant: Foto quer, im Sucher deckungsgleich mit der Vorschau.
        XCTAssertEqual(LevelAngles.liveOrientation(screen: 90, exposed: 0), .right)
        XCTAssertEqual(LevelAngles.liveOrientation(screen: 90, exposed: 180), .left)
        XCTAssertEqual(LevelAngles.liveOrientation(screen: 90, exposed: 270), .down)
        // Dreht die Verbindung schon selbst, wird nicht doppelt gedreht; krumme Werte rasten ein.
        XCTAssertEqual(LevelAngles.upright.plateTurn(delivered: 90), QuarterTurn.none)
        XCTAssertEqual(LevelAngles(photo: 360, screen: 90).plateTurn(delivered: 0), QuarterTurn.none)
        XCTAssertEqual(LevelAngles(photo: 88.7, screen: 90).plateTurn(delivered: 0), .clockwise)
        XCTAssertEqual(LevelAngles(photo: 0, screen: 90).plateTurn(delivered: 90), .counterClockwise)
    }

    /// Sensorbild mit heller linker oberer Ecke: Foto, Vorher-Bild und Zwischenstände müssen in jeder Lage gleich liegen.
    func testExposureKeepsOneOrientationFromStartToEnd() throws {
        var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, 64, 32, kCVPixelFormatType_32BGRA, nil, &made)
        let buffer = try XCTUnwrap(made)
        CVPixelBufferLockBaseAddress(buffer, [])
        let base = try XCTUnwrap(CVPixelBufferGetBaseAddress(buffer)).assumingMemoryBound(to: UInt8.self)
        let row = CVPixelBufferGetBytesPerRow(buffer)
        for y in 0 ..< 32 { for x in 0 ..< 64 { for c in 0 ..< 4 { base[y * row + x * 4 + c] = x < 32 && y < 16 ? 255 : 0 } } }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        // Wo die helle Ecke im aufrechten Foto liegt: (rechts?, unten?)
        let corners: [(QuarterTurn, Int, Int, Bool, Bool)] = [(.none, 64, 32, false, false), (.clockwise, 32, 64, true, false),
                                                              (.half, 64, 32, true, true), (.counterClockwise, 32, 64, false, true)]
        for (turn, width, height, right, below) in corners {
            let tap = ExposureTap(mode: .lightPaint, framesPerSecond: 30, cap: nil, longEdge: 1920, turn: turn,
                                  spoolFolder: place("turn"))
            for i in 0 ..< 4 { XCTAssertNotNil(tap.ingest(buffer, stamp: Double(i) / 30)) }
            let run = try XCTUnwrap(tap.seal(ending: .stopped))
            let step = try XCTUnwrap(run.spool?.steps.first.flatMap { StillEncoder.load($0.file) })
            let images = [try run.plate.develop(.neutral, longEdge: nil), try XCTUnwrap(run.before), step]
            for image in images {
                XCTAssertEqual([image.width, image.height], [width, height], "\(turn)")
                XCTAssertGreaterThan(level(image, right: right, below: below), 200, "\(turn)")
                XCTAssertLessThan(level(image, right: !right, below: !below), 60, "\(turn)")
            }
            run.spool?.discard()
        }
    }

    /// Helligkeit in der Mitte eines Bildviertels.
    private func level(_ image: CGImage, right: Bool, below: Bool) -> Int {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        bytes.withUnsafeMutableBytes { raw in
            let context = CGContext(data: raw.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                                    bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        let x = image.width * (right ? 3 : 1) / 4
        let y = image.height * (below ? 3 : 1) / 4
        return Int(bytes[(y * image.width + x) * 4])
    }

    func testPicturesFromVersionOneStayReadable() throws {
        let folder = place("old")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Wortlaut, wie ihn 1.0 schreibt (JSONEncoder ohne Optionen).
        let id = "0B5B3E0C-6B0E-4F7E-9C39-3E0B6C0F1A11"
        let note = #"{"id":"\#(id)","mode":"silk","seconds":12.5,"frames":375,"created":787000000}"#
        try Data(note.utf8).write(to: folder.appendingPathComponent("\(id).json"))
        let archive = ExposureArchive(folder: folder)
        XCTAssertEqual(archive.items.count, 1)
        let entry = try XCTUnwrap(archive.items.first)
        XCTAssertEqual(entry.mode, .silk)
        XCTAssertNil(archive.clipURL(entry.id), "alte Bilder haben einfach keinen Clip")
        XCTAssertFalse(archive.attachClip(folder.appendingPathComponent("fehlt.mp4"), to: entry))
        XCTAssertEqual(archive.items.count, 1)
    }

    func testCancelledExposureLeavesNoSteps() async throws {
        let spool = place("cancelled")
        let url = try XCTUnwrap(DemoGallery.clipURL("writing"))
        let flag = StopFlag()
        do {
            _ = try await ReelProcessor.process(url: url, mode: .lightPaint, longEdge: 480, cap: nil, spoolFolder: spool,
                                                live: { _, _ in flag.raise() }, cancelled: { flag.raised })
            XCTFail("Abbruch erwartet")
        } catch {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: spool.path))
    }

    func testBroomTakesLeftoversAndNothingElse() throws {
        let caches = place("caches"), temp = place("temp")
        for (base, names) in [(caches, ["spool-1", "demo-v1"]), (temp, ["imports", "out", "fremd"])] {
            for name in names {
                try FileManager.default.createDirectory(at: base.appendingPathComponent(name), withIntermediateDirectories: true)
            }
        }
        try Data([1]).write(to: temp.appendingPathComponent("Lumenspur-20261213.mp4"))
        let found = Set(LeftoverBroom.stale(caches: caches, temp: temp).map(\.lastPathComponent))
        XCTAssertEqual(found, ["spool-1", "imports", "out", "Lumenspur-20261213.mp4"])
    }

    func testClosingLine() {
        XCTAssertTrue(ClipWish.closingLine(seconds: 14.9).contains("15"))
        XCTAssertTrue(ClipWish.closingLine(seconds: 200).contains("3:20"))
        XCTAssertFalse(ClipWish.closingLine(seconds: 0.4).contains("0"))
        for seconds in [0.2, 1, 7, 59.6, 3600] { XCTAssertFalse(ClipWish.closingLine(seconds: seconds).contains("clip.")) }
    }

    func testWhatIsFreeAndWhatNeedsPro() {
        XCTAssertTrue(AccessRules.clipOpen(.free, pro: false, vouchers: 0), "kurzer Clip mit Schriftzug für alle")
        for wish in [ClipWish.taster, ClipWish(long: false, captioned: false, signed: false), ClipWish(long: false, captioned: true, signed: false)] {
            XCTAssertFalse(AccessRules.clipOpen(wish, pro: false, vouchers: 0))
            XCTAssertTrue(AccessRules.clipOpen(wish, pro: false, vouchers: 1))
            XCTAssertTrue(AccessRules.clipOpen(wish, pro: true, vouchers: 0))
        }
    }

    func testScreenStaysAwakeOnlyWhileExposing() {
        for moment in [FinderModel.Moment.counting(3), .exposing, .finishing] { XCTAssertTrue(moment.keepsScreenAwake) }
        for moment in [FinderModel.Moment.preparing, .ready, .denied, .noCamera, .broken] { XCTAssertFalse(moment.keepsScreenAwake) }
    }

    func testImportIsOnlyChargedWhenItWorked() {
        let bench = Workbench(boot: BootArgs(["-lumenspurUITest"]))
        bench.knobs.vouchers = 2
        XCTAssertFalse(bench.knobs.firstImportUsed)
        bench.settleImport()
        XCTAssertTrue(bench.knobs.firstImportUsed)
        XCTAssertEqual(bench.knobs.vouchers, 2)
        bench.settleImport()
        XCTAssertEqual(bench.knobs.vouchers, 1)
    }

    func testPriceReloadAndRestoreAlwaysAnswer() async {
        let ring = ProKeyring(boot: BootArgs(["-lumenspurUITest", "-lumenspurNoStore"]))
        await ring.fetchOffer()
        XCTAssertEqual(ring.phase, .unavailable)
        XCTAssertNil(ring.priceLabel, "kein erfundener Preis")
        await ring.recoverPurchase()
        XCTAssertNotNil(ring.message)
        await ring.fetchOffer()
        XCTAssertEqual(ring.phase, .ready)
        XCTAssertNotNil(ring.priceLabel)
        ring.forgetMessage()
        XCTAssertNil(ring.message)
        let owner = ProKeyring(boot: BootArgs(["-lumenspurUITest", "-lumenspurPro"]))
        await owner.recoverPurchase()
        XCTAssertTrue(owner.unlocked)
        XCTAssertEqual(owner.message, String(localized: "leaflet.restore.done"))
    }
}
