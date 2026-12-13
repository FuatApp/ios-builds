import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Sammelt Zwischenstände der Belichtung als kleine JPEGs auf der Platte; daraus baut `StoryClip` den
/// Clip „So entstand es“. Die Zahl der Zwischenbilder ist begrenzt: läuft der Vorrat voll, fällt
/// jedes zweite weg und nur noch jedes doppelt so vielte Angebot wird genommen. So bleiben Platte
/// und Speicher bei jeder Belichtungsdauer begrenzt.
public final class TimelapseSpool {
    /// Ein Zwischenstand: Bilddatei und belichtete Zeit in Sekunden.
    public struct Interim: Equatable, Sendable {
        public let file: URL
        public let seconds: Double
    }

    public let folder: URL
    public let capacity: Int
    public private(set) var stride: Int
    private var offers = 0
    public private(set) var steps: [Interim] = []
    private var serial = 0

    /// `firstStride`: nur jedes so vielte Angebot wird gerechnet (Kamera: jedes zweite Bild).
    public init(folder: URL, capacity: Int = 240, firstStride: Int = 1) throws {
        self.folder = folder
        self.capacity = max(capacity, 8)
        stride = max(firstStride, 1)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    public var keptCount: Int { steps.count }

    /// Bietet einen Zwischenstand an. `render` wird nur aufgerufen, wenn das Angebot genommen wird;
    /// sonst zählt das Angebot nur (kein Rechenaufwand).
    public func offer(at seconds: Double, rendering render: () throws -> CGImage?) throws {
        defer { offers += 1 }
        guard offers % stride == 0, let image = try render() else { return }
        let file = folder.appendingPathComponent(String(format: "step-%06d.jpg", serial))
        serial += 1
        try StillEncoder.writeJPEG(image, to: file, quality: 0.85)
        steps.append(Interim(file: file, seconds: seconds))
        if steps.count > capacity { thin() }
    }

    private func thin() {
        var survivors: [Interim] = []
        for (index, step) in steps.enumerated() {
            if index % 2 == 0 { survivors.append(step) } else { try? FileManager.default.removeItem(at: step.file) }
        }
        steps = survivors
        stride *= 2
    }

    /// Löscht alle Zwischenbilder.
    public func discard() {
        try? FileManager.default.removeItem(at: folder)
        steps.removeAll()
    }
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
