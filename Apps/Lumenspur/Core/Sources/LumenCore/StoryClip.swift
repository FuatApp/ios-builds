import Accelerate
import AVFoundation
import CoreGraphics
import CoreText
import CoreVideo
import Foundation
import ImageIO

/// Beschriftung im Clip: mitlaufende Belichtungsuhr, Schlusszeile und (Gratisversion) der Schriftzug.
/// Texte und Schriften liefert die App; Größen rechnet der Maler passend zur Leinwand.
public struct StoryCaption {
    public var clock: (Double) -> String
    public var closing: String
    public var signature: String?
    public var clockFont: CTFont
    public var textFont: CTFont

    public init(clock: @escaping (Double) -> String, closing: String, signature: String?, clockFont: CTFont,
                textFont: CTFont) {
        self.clock = clock
        self.closing = closing
        self.signature = signature
        self.clockFont = clockFont
        self.textFont = textFont
    }
}

/// Länge, Maße und Beschriftung eines Clips.
public struct StoryRecipe {
    /// Sekunden, in denen sich das Bild aufbaut.
    public var motion: Double
    /// Sekunden, in denen das fertige Foto steht.
    public var hold: Double
    public var caption: StoryCaption?
    public var canvas = PlateSize(width: 1080, height: 1920)
    public var fps: Int32 = 30

    public init(motion: Double, hold: Double, caption: StoryCaption?) {
        self.motion = motion
        self.hold = hold
        self.caption = caption
    }

    public var motionTicks: Int { max(Int((motion * Double(fps)).rounded()), 1) }
    public var allTicks: Int { motionTicks + max(Int((hold * Double(fps)).rounded()), 0) }
}

public enum StoryTrouble: Error, Equatable {
    case writerRefused
    case writer(String)
}

/// Malt die einzelnen Bilder des Clips. Hält höchstens zwei Zwischenstände im Speicher.
public final class StoryPainter {
    public let recipe: StoryRecipe
    public let tempo: StoryTempo
    private let steps: [TimelapseSpool.Interim]
    private let final: CGImage
    private let table: [UInt8]?
    private let identity = [UInt8](0 ... 255)
    private var shelf: [(index: Int, image: CGImage)] = []

    /// Akzentfarbe (Orange der App) für Punkt und Schriftzug.
    private static let ember = CGColor(red: 1, green: 0.541, blue: 0.239, alpha: 1)
    private static let paper = CGColor(red: 0.95, green: 0.937, blue: 0.918, alpha: 1)
    private static let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    /// Überblendung vom letzten Zwischenstand zum fertigen Foto, in Sekunden.
    private static let settle = 0.4

    /// `final` ist schon entwickelt; `look` (Regler des Nutzers) gilt für die Zwischenstände.
    /// `cancelled` bricht das Vorab-Lesen der Zwischenstände ab; der Maler ist dann nicht mehr zu gebrauchen.
    public init(steps: [TimelapseSpool.Interim], final: CGImage, look: DevelopCurve, recipe: StoryRecipe,
                cancelled: () -> Bool = { false }) {
        self.steps = steps
        self.final = final
        self.recipe = recipe
        table = look == .neutral ? nil : (0 ... 255).map { UInt8((look.apply(Float($0) / 255) * 255).rounded()) }
        tempo = StoryTempo(growth: Self.growth(of: steps, cancelled: cancelled))
    }

    /// Wie stark sich aufeinanderfolgende Zwischenstände unterscheiden (kleine Graustufenbilder).
    static func growth(of steps: [TimelapseSpool.Interim], cancelled: () -> Bool) -> [Double] {
        guard steps.count > 1 else { return [] }
        let side = 32
        var previous: [UInt8]?
        var out: [Double] = []
        for step in steps {
            if cancelled() { break }
            autoreleasepool {
                var gray = [UInt8](repeating: 0, count: side * side)
                if let image = StillEncoder.load(step.file) {
                    gray.withUnsafeMutableBytes { raw in
                        let context = CGContext(data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                                bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
                                                bitmapInfo: CGImageAlphaInfo.none.rawValue)
                        context?.interpolationQuality = .medium
                        context?.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
                    }
                }
                if let before = previous {
                    let gap = zip(gray, before).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
                    out.append(Double(gap))
                }
                previous = gray
            }
        }
        return out
    }

    /// Ein fertiges Bild des Clips ohne Umweg über die Videodatei (Tests).
    public func still(tick: Int) -> CGImage? {
        let width = recipe.canvas.width
        let height = recipe.canvas.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        return bytes.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return nil }
            return paint(tick: tick, into: base, bytesPerRow: width * 4, snapshot: true)
        }
    }

    /// Malt Bild `tick` in einen BGRA-Speicher; mit `snapshot` zusätzlich als Bild zurück.
    @discardableResult
    public func paint(tick: Int, into base: UnsafeMutableRawPointer, bytesPerRow: Int, snapshot: Bool) -> CGImage? {
        let width = recipe.canvas.width
        let height = recipe.canvas.height
        let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let context = CGContext(data: base, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: bytesPerRow, space: Self.space, bitmapInfo: info) else { return nil }
        context.interpolationQuality = .high
        let motion = recipe.motionTicks
        let ready = steps.isEmpty ? 1 : settled(tick: tick)
        var seconds = steps.last?.seconds ?? 0
        if ready < 1 {
            let spot = tempo.spot(at: motion > 1 ? Double(min(tick, motion - 1)) / Double(motion - 1) : 1)
            let upper = min(spot.lower + 1, steps.count - 1)
            seconds = steps[spot.lower].seconds + (steps[upper].seconds - steps[spot.lower].seconds) * spot.blend
            scene(of: step(spot.lower), in: context)
            if spot.blend > 0, upper != spot.lower { overlay(step(upper), strength: spot.blend, in: context) }
            if let table {
                context.flush()
                var area = vImage_Buffer(data: base, height: vImagePixelCount(height), width: vImagePixelCount(width),
                                         rowBytes: bytesPerRow)
                var same = area // Ziel = Quelle
                // Speicherfolge B, G, R, ungenutzt.
                vImageTableLookUp_ARGB8888(&area, &same, table, table, table, identity, vImage_Flags(kvImageNoFlags))
            }
            if ready > 0 { overlay(final, strength: ready, in: context) }
        } else {
            scene(of: final, in: context)
        }
        if let caption = recipe.caption { write(caption, seconds: seconds, ready: ready, in: context) }
        context.flush()
        return snapshot ? context.makeImage() : nil
    }

    /// 0 während des Aufbaus, dann in 0,4 s auf 1 (fertiges Foto).
    private func settled(tick: Int) -> Double {
        let past = tick - recipe.motionTicks + 1
        guard past > 0 else { return 0 }
        return min(Double(past) / max(Self.settle * Double(recipe.fps), 1), 1)
    }

    private func step(_ index: Int) -> CGImage {
        if let held = shelf.first(where: { $0.index == index }) { return held.image }
        let image = StillEncoder.load(steps[index].file) ?? final
        if shelf.count > 1 { shelf.removeFirst() }
        shelf.append((index, image))
        return image
    }

    // MARK: Bild

    private func overlay(_ image: CGImage, strength: Double, in context: CGContext) {
        context.saveGState()
        context.setAlpha(CGFloat(strength))
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        scene(of: image, in: context)
        context.endTransparencyLayer()
        context.restoreGState()
    }

    /// Das ganze Bild, eingepasst. Bleibt Rand (Querformat-Video), füllt ihn dasselbe Bild weich und dunkel.
    private func scene(of image: CGImage, in context: CGContext) {
        let full = CGRect(x: 0, y: 0, width: recipe.canvas.width, height: recipe.canvas.height)
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(full)
        let w = Double(image.width)
        let h = Double(image.height)
        let inside = min(full.width / w, full.height / h)
        let outside = max(full.width / w, full.height / h)
        if outside > inside * 1.02, let soft = Self.softened(image) {
            context.saveGState()
            context.setAlpha(0.4)
            context.draw(soft, in: Self.centered(w * outside, h * outside, in: full))
            context.restoreGState()
        }
        context.draw(image, in: Self.centered(w * inside, h * inside, in: full))
    }

    private static func centered(_ width: Double, _ height: Double, in full: CGRect) -> CGRect {
        CGRect(x: full.midX - width / 2, y: full.midY - height / 2, width: width, height: height)
    }

    /// Sehr kleine Fassung; groß gezeichnet wirkt sie wie stark weichgezeichnet.
    private static func softened(_ image: CGImage) -> CGImage? {
        let small = PlateSize(width: image.width, height: image.height).fitted(longEdge: 28)
        let context = CGContext(data: nil, width: small.width, height: small.height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        context?.interpolationQuality = .medium
        context?.draw(image, in: CGRect(x: 0, y: 0, width: small.width, height: small.height))
        return context?.makeImage()
    }

    // MARK: Schrift (Maße für 1080 × 1920, außerhalb der Bedienflächen von Storys)

    private func write(_ caption: StoryCaption, seconds: Double, ready: Double, in context: CGContext) {
        let unit = Double(recipe.canvas.height) / 1920
        let width = Double(recipe.canvas.width)
        context.saveGState()
        if ready > 0 {
            let colors = [CGColor(red: 0, green: 0, blue: 0, alpha: 0.6 * ready), CGColor(red: 0, green: 0, blue: 0, alpha: 0)]
            if let shade = CGGradient(colorsSpace: Self.space, colors: colors as CFArray, locations: [0.35, 1]) {
                context.drawLinearGradient(shade, start: .zero, end: CGPoint(x: 0, y: 820 * unit), options: [])
            }
        }
        context.setShadow(offset: .zero, blur: 18 * unit, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.9))
        if ready < 1 {
            context.setAlpha(1 - ready)
            let floor = 1570 * unit
            context.setFillColor(Self.ember)
            context.fillEllipse(in: CGRect(x: 84 * unit, y: floor + 5 * unit, width: 28 * unit, height: 28 * unit))
            let line = Self.line(caption.clock(seconds), font: caption.clockFont, size: 52 * unit, color: Self.paper)
            context.textPosition = CGPoint(x: 134 * unit, y: floor)
            CTLineDraw(line, context)
        }
        if ready > 0 {
            context.setAlpha(ready)
            centerLine(caption.closing, font: caption.textFont, size: 62 * unit, color: Self.paper, baseline: 480 * unit,
                       width: width, in: context)
            if let signature = caption.signature {
                centerLine(signature, font: caption.textFont, size: 44 * unit, color: Self.ember, baseline: 400 * unit,
                           width: width, in: context)
            }
        }
        context.restoreGState()
    }

    private func centerLine(_ text: String, font: CTFont, size: Double, color: CGColor, baseline: Double, width: Double,
                            in context: CGContext) {
        var line = Self.line(text, font: font, size: size, color: color)
        var span = CTLineGetTypographicBounds(line, nil, nil, nil)
        let room = width * 0.86
        if span > room {
            line = Self.line(text, font: font, size: size * room / span, color: color)
            span = CTLineGetTypographicBounds(line, nil, nil, nil)
        }
        context.textPosition = CGPoint(x: (width - span) / 2, y: baseline)
        CTLineDraw(line, context)
    }

    private static func line(_ text: String, font: CTFont, size: Double, color: CGColor) -> CTLine {
        let sized = CTFontCreateCopyWithAttributes(font, CGFloat(size), nil, nil)
        let attributes = [kCTFontAttributeName: sized, kCTForegroundColorAttributeName: color] as [CFString: Any] as CFDictionary
        return CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, attributes))
    }
}

/// Schreibt den Clip als MP4 (H.264, ohne Ton). Abbrechbar; eine angefangene Datei bleibt nie liegen.
public enum StoryClip {
    /// `progress` meldet den Anteil und etwa fünfmal je Clip-Sekunde das gerade gemalte Bild.
    public static func write(steps: [TimelapseSpool.Interim], final: CGImage, look: DevelopCurve, recipe: StoryRecipe,
                             to url: URL,
                             progress: @Sendable (Double, CGImage?) -> Void = { _, _ in }) async throws {
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        do {
            try await fill(writer, steps: steps, final: final, look: look, recipe: recipe, progress: progress)
        } catch {
            if writer.status == .writing { writer.cancelWriting() }
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    private static func fill(_ writer: AVAssetWriter, steps: [TimelapseSpool.Interim], final: CGImage, look: DevelopCurve,
                             recipe: StoryRecipe, progress: @Sendable (Double, CGImage?) -> Void) async throws {
        let canvas = recipe.canvas
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: canvas.width, AVVideoHeightKey: canvas.height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: max(canvas.pixelCount * 5, 400_000)]
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: canvas.width, kCVPixelBufferHeightKey as String: canvas.height
        ])
        guard writer.canAdd(input) else { throw StoryTrouble.writerRefused }
        writer.add(input)
        guard writer.startWriting() else { throw trouble(writer, "start") }
        writer.startSession(atSourceTime: .zero)

        let painter = StoryPainter(steps: steps, final: final, look: look, recipe: recipe,
                                   cancelled: { Task.isCancelled })
        try Task.checkCancellation()
        let total = recipe.allTicks
        for tick in 0 ..< total {
            // Scheitert der Schreiber (App im Hintergrund), würde er nie wieder bereit: dann aufhören.
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing else { throw trouble(writer, "stalled") }
                try await Task.sleep(nanoseconds: 3_000_000)
            }
            try Task.checkCancellation()
            try autoreleasepool {
                guard let pool = adaptor.pixelBufferPool else { throw trouble(writer, "pool") }
                var made: CVPixelBuffer?
                CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
                guard let buffer = made else { throw StoryTrouble.writerRefused }
                CVPixelBufferLockBaseAddress(buffer, [])
                var shown: CGImage?
                if let base = CVPixelBufferGetBaseAddress(buffer) {
                    shown = painter.paint(tick: tick, into: base, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                          snapshot: tick % 6 == 0)
                }
                CVPixelBufferUnlockBaseAddress(buffer, [])
                let stamp = CMTime(value: CMTimeValue(tick), timescale: recipe.fps)
                guard adaptor.append(buffer, withPresentationTime: stamp) else { throw trouble(writer, "append") }
                progress(Double(tick + 1) / Double(total), shown)
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw trouble(writer, "finish") }
    }

    private static func trouble(_ writer: AVAssetWriter, _ place: String) -> StoryTrouble {
        .writer(writer.error?.localizedDescription ?? place)
    }
}
