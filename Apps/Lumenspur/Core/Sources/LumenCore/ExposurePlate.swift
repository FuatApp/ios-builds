import CoreGraphics
import CoreVideo
import Foundation

/// Der wachsende Belichtungsstapel. Hält nur den Stapel selbst (und beim Blitz-am-Ende-Modus das
/// letzte Bild), nie eine Liste von Bildern: der Speicher bleibt bei jeder Belichtungsdauer gleich.
public protocol ExposurePlate: AnyObject {
    var law: BlendLaw { get }
    var size: PlateSize { get }
    /// Wie viele Bilder schon eingegangen sind.
    var absorbed: Int { get }
    /// Nimmt ein BGRA-Bild auf; `turn` dreht es aufrecht, die Größe wird auf `size` abgebildet.
    func absorb(_ pixels: CVPixelBuffer, turn: QuarterTurn) throws
    /// Zusammengesetztes Ergebnis vor der Kurve, RGB-Gleitkomma (Tests, HEIF-Ausgabe).
    func linearRGB() throws -> [Float]
    /// Entwickeltes 8-Bit-Bild; `longEdge` verkleinert (Vorschau, Entstehungsvideo).
    func develop(_ curve: DevelopCurve, longEdge: Int?) throws -> CGImage
    /// Beginnt von vorn.
    func clear()
}

public enum PlateTrouble: Error, Equatable {
    case noGPU
    case shaderBuild(String)
    case allocation
    case pixelFormat(OSType)
    case gpuFault(String)
    case nothingAbsorbed
}

/// Baut aus 8-Bit-RGBA-Bytes ein CGImage (sRGB).
enum ImageForge {
    static func image(rgba bytes: [UInt8], size: PlateSize) -> CGImage? {
        let data = Data(bytes) as CFData
        guard let provider = CGDataProvider(data: data),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: size.width, height: size.height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: size.width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// Wählt die schnellste verfügbare Rechnung: Metal, sonst die CPU-Fassung.
public enum PlateFoundry {
    public static func make(law: BlendLaw, size: PlateSize) -> ExposurePlate {
        if let gpu = try? MetalPlate(law: law, size: size) { return gpu }
        return ArithmeticPlate(law: law, size: size)
    }
}
