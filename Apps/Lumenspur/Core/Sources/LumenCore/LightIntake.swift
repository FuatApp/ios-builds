import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import ImageIO

/// Ein Bild aus einer Quelle: BGRA-Pixelpuffer plus Zeitpunkt in Sekunden ab Beginn.
public struct IntakeFrame {
    public let pixels: CVPixelBuffer
    public let seconds: Double

    public init(pixels: CVPixelBuffer, seconds: Double) {
        self.pixels = pixels
        self.seconds = seconds
    }
}

/// Gemeinsame Schnittstelle für Kamera, Videodatei und Bildfolge. Die Belichtung kennt nur sie,
/// darum prüfen die Tests die ganze Rechnung mit Dateien, ohne Kamera.
public protocol LightIntake: AnyObject {
    /// Maße des Quellbilds, wie es dekodiert wird (vor Drehung).
    var rawSize: PlateSize { get }
    /// Drehung, mit der das Bild aufrecht steht.
    var turn: QuarterTurn { get }
    /// Bilder je Sekunde (Schätzung der Quelle).
    var framesPerSecond: Double { get }
    /// Nächstes Bild oder `nil` am Ende.
    func pull() throws -> IntakeFrame?
}

public enum IntakeTrouble: Error, Equatable {
    case noVideoTrack
    case unreadable(String)
    case emptySequence
    case pixelBufferRefused(Int32)
}

/// Liest eine Videodatei Bild für Bild (AVAssetReader, BGRA). Hält nie mehr als ein Bild.
public final class ReelIntake: LightIntake {
    public let rawSize: PlateSize
    public let turn: QuarterTurn
    public let framesPerSecond: Double
    /// Länge laut Datei, für den Fortschritt.
    public let duration: Double

    private let reader: AVAssetReader
    private let output: AVAssetReaderTrackOutput

    private init(reader: AVAssetReader, output: AVAssetReaderTrackOutput, size: PlateSize,
                 turn: QuarterTurn, rate: Double, duration: Double) {
        self.reader = reader
        self.output = output
        self.rawSize = size
        self.turn = turn
        self.framesPerSecond = rate
        self.duration = duration
    }

    /// Öffnet die Datei und bereitet das Lesen vor.
    public static func open(_ url: URL) async throws -> ReelIntake {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw IntakeTrouble.noVideoTrack
        }
        let (natural, transform, rate) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let length = try await asset.load(.duration)
        let reader: AVAssetReader
        do { reader = try AVAssetReader(asset: asset) } catch {
            throw IntakeTrouble.unreadable(error.localizedDescription)
        }
        let settings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()
        ]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw IntakeTrouble.unreadable("output") }
        reader.add(output)
        guard reader.startReading() else {
            throw IntakeTrouble.unreadable(reader.error?.localizedDescription ?? "start")
        }
        let size = PlateSize(width: Int(natural.width.rounded()), height: Int(natural.height.rounded()))
        return ReelIntake(reader: reader, output: output, size: size, turn: QuarterTurn(transform: transform),
                          rate: rate > 0 ? Double(rate) : 30, duration: max(length.seconds, 0))
    }

    public func pull() throws -> IntakeFrame? {
        while let sample = output.copyNextSampleBuffer() {
            guard let pixels = CMSampleBufferGetImageBuffer(sample) else { continue }
            let stamp = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            return IntakeFrame(pixels: pixels, seconds: stamp.isFinite ? stamp : 0)
        }
        if reader.status == .failed {
            throw IntakeTrouble.unreadable(reader.error?.localizedDescription ?? "failed")
        }
        return nil
    }

    public func cancel() { reader.cancelReading() }
}

/// Bildfolge aus Dateien (PNG/JPEG), z. B. Testreihen. Lädt jedes Bild erst beim Abruf.
public final class StillRunIntake: LightIntake {
    public let rawSize: PlateSize
    public let turn: QuarterTurn = .none
    public let framesPerSecond: Double
    private let files: [URL]
    private var cursor = 0

    public init(files: [URL], framesPerSecond: Double = 30) throws {
        guard let first = files.first, let image = Self.decode(first) else { throw IntakeTrouble.emptySequence }
        self.files = files
        self.framesPerSecond = framesPerSecond
        rawSize = PlateSize(width: image.width, height: image.height)
    }

    public func pull() throws -> IntakeFrame? {
        guard cursor < files.count else { return nil }
        defer { cursor += 1 }
        guard let image = Self.decode(files[cursor]) else {
            throw IntakeTrouble.unreadable(files[cursor].lastPathComponent)
        }
        let pixels = try PixelCrate.bgra(from: image)
        return IntakeFrame(pixels: pixels, seconds: Double(cursor) / framesPerSecond)
    }

    static func decode(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCache: false] as CFDictionary)
    }
}

/// Hilfen rund um BGRA-Pixelpuffer.
public enum PixelCrate {
    /// Zeichnet ein Bild 1:1 in einen neuen BGRA-Puffer (ohne Farbumrechnung, Gerät-RGB).
    public static func bgra(from image: CGImage) throws -> CVPixelBuffer {
        var made: CVPixelBuffer?
        let attributes: [String: Any] = [kCVPixelBufferCGImageCompatibilityKey as String: true,
                                         kCVPixelBufferCGBitmapContextCompatibilityKey as String: true]
        let status = CVPixelBufferCreate(kCFAllocatorDefault, image.width, image.height,
                                         kCVPixelFormatType_32BGRA, attributes as CFDictionary, &made)
        guard status == kCVReturnSuccess, let buffer = made else { throw IntakeTrouble.pixelBufferRefused(status) }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: image.width,
                                      height: image.height, bitsPerComponent: 8,
                                      bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: rgbSpace(of: image),
                                      bitmapInfo: info) else {
            throw IntakeTrouble.pixelBufferRefused(-1)
        }
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return buffer
    }

    /// Farbraum des Bildes, solange er RGB ist; sonst Geräte-RGB. So bleiben Pixelwerte unverändert.
    private static func rgbSpace(of image: CGImage) -> CGColorSpace {
        if let own = image.colorSpace, own.model == .rgb { return own }
        return CGColorSpaceCreateDeviceRGB()
    }
}
