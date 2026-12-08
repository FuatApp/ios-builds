import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Sammelt Zwischenstände der Belichtung als kleine JPEGs auf der Platte und baut daraus das
/// Entstehungsvideo (9:16). Die Zahl der Zwischenbilder ist begrenzt: läuft der Vorrat voll, fällt
/// jedes zweite weg und nur noch jedes doppelt so vielte Angebot wird genommen. So bleiben Platte
/// und Speicher bei jeder Belichtungsdauer begrenzt.
public final class TimelapseSpool {
    public let folder: URL
    public let capacity: Int
    public private(set) var stride = 1
    private var offers = 0
    private var kept: [URL] = []
    private var serial = 0

    public init(folder: URL, capacity: Int = 240) throws {
        self.folder = folder
        self.capacity = max(capacity, 8)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    public var keptCount: Int { kept.count }

    /// Bietet einen Zwischenstand an. `render` wird nur aufgerufen, wenn das Angebot genommen wird;
    /// sonst zählt das Angebot nur (kein Rechenaufwand).
    public func offer(rendering render: () throws -> CGImage?) throws {
        defer { offers += 1 }
        guard offers % stride == 0, let image = try render() else { return }
        let file = folder.appendingPathComponent(String(format: "step-%06d.jpg", serial))
        serial += 1
        try StillEncoder.writeJPEG(image, to: file, quality: 0.85)
        kept.append(file)
        if kept.count > capacity { thin() }
    }

    private func thin() {
        var survivors: [URL] = []
        for (index, file) in kept.enumerated() {
            if index % 2 == 0 { survivors.append(file) } else { try? FileManager.default.removeItem(at: file) }
        }
        kept = survivors
        stride *= 2
    }

    /// Wie viele Videobilder bei `seconds` Laufzeit und `fps` entstehen (ohne Standbild am Ende).
    public static func motionFrames(seconds: Double, fps: Int32) -> Int { Int((seconds * Double(fps)).rounded()) }

    /// Schreibt das Video: Zwischenstände gleichmäßig auf `seconds` verteilt, danach `hold` Sekunden
    /// das fertige Bild `final`. Bilder werden auf schwarzem 9:16-Grund eingepasst.
    public func render(to url: URL, final: CGImage, seconds: Double = 12, hold: Double = 1.5,
                       canvas: PlateSize = PlateSize(width: 1080, height: 1920), fps: Int32 = 30) async throws {
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let settings: [String: Any] = [AVVideoCodecKey: AVVideoCodecType.h264,
                                       AVVideoWidthKey: canvas.width, AVVideoHeightKey: canvas.height]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let attributes: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                                         kCVPixelBufferWidthKey as String: canvas.width,
                                         kCVPixelBufferHeightKey as String: canvas.height]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input,
                                                           sourcePixelBufferAttributes: attributes)
        guard writer.canAdd(input) else { throw SpoolTrouble.writerRefused }
        writer.add(input)
        guard writer.startWriting() else { throw SpoolTrouble.writer(writer.error?.localizedDescription ?? "") }
        writer.startSession(atSourceTime: .zero)

        let motion = Self.motionFrames(seconds: seconds, fps: fps)
        let still = Int((hold * Double(fps)).rounded())
        var shownIndex = -1
        var shown: CGImage?
        for tick in 0 ..< motion + still {
            let pick: CGImage
            if tick >= motion || kept.isEmpty {
                pick = final
            } else {
                let index = min(tick * kept.count / max(motion, 1), kept.count - 1)
                if index != shownIndex {
                    shown = StillEncoder.load(kept[index])
                    shownIndex = index
                }
                pick = shown ?? final
            }
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 3_000_000) }
            guard let pool = adaptor.pixelBufferPool else { throw SpoolTrouble.writerRefused }
            var made: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
            guard let buffer = made else { throw SpoolTrouble.writerRefused }
            Self.paint(pick, into: buffer, canvas: canvas)
            let stamp = CMTime(value: CMTimeValue(tick), timescale: fps)
            if !adaptor.append(buffer, withPresentationTime: stamp) {
                throw SpoolTrouble.writer(writer.error?.localizedDescription ?? "append")
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        if writer.status != .completed { throw SpoolTrouble.writer(writer.error?.localizedDescription ?? "finish") }
    }

    /// Löscht alle Zwischenbilder.
    public func discard() {
        try? FileManager.default.removeItem(at: folder)
        kept.removeAll()
    }

    private static func paint(_ image: CGImage, into buffer: CVPixelBuffer, canvas: PlateSize) {
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: canvas.width,
                                      height: canvas.height, bitsPerComponent: 8,
                                      bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: info) else { return }
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: canvas.width, height: canvas.height))
        let scale = min(Double(canvas.width) / Double(image.width), Double(canvas.height) / Double(image.height))
        let w = Double(image.width) * scale
        let h = Double(image.height) * scale
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: (Double(canvas.width) - w) / 2, y: (Double(canvas.height) - h) / 2,
                                       width: w, height: h))
    }
}

public enum SpoolTrouble: Error, Equatable {
    case writerRefused
    case writer(String)
}

/// Schreibt und liest Standbilder (JPEG, HEIF).
public enum StillEncoder {
    public static func writeJPEG(_ image: CGImage, to url: URL, quality: Double = 0.92) throws {
        try write(image, to: url, type: .jpeg, quality: quality)
    }

    public static func write(_ image: CGImage, to url: URL, type: UTType, quality: Double) throws {
        guard let target = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else {
            throw StillTrouble.encoderMissing(type.identifier)
        }
        CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(target) else { throw StillTrouble.encodeFailed(type.identifier) }
    }

    public static func load(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}

public enum StillTrouble: Error, Equatable {
    case encoderMissing(String)
    case encodeFailed(String)
}
