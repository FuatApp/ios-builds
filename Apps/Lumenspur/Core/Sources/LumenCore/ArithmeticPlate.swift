import CoreGraphics
import CoreVideo
import Foundation

/// Der gleiche Stapel auf der CPU: Rückfall ohne Metal und zweite, unabhängige Rechnung für die Tests.
/// Speicher: drei Gleitkommawerte je Pixel (plus das letzte Bild beim Blitz-am-Ende-Modus).
public final class ArithmeticPlate: ExposurePlate {
    public let law: BlendLaw
    public let size: PlateSize
    public private(set) var absorbed = 0

    private var stack: [Float]
    private var latest: [Float]

    public init(law: BlendLaw, size: PlateSize) {
        self.law = law
        self.size = size
        stack = [Float](repeating: 0, count: size.pixelCount * 3)
        latest = law == .rearCurtain ? [Float](repeating: 0, count: size.pixelCount * 3) : []
    }

    public func clear() { absorbed = 0 }

    public func absorb(_ pixels: CVPixelBuffer, turn: QuarterTurn) throws {
        let format = CVPixelBufferGetPixelFormatType(pixels)
        guard format == kCVPixelFormatType_32BGRA else { throw PlateTrouble.pixelFormat(format) }
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pixels)?.assumingMemoryBound(to: UInt8.self) else {
            throw PlateTrouble.allocation
        }
        let stride = CVPixelBufferGetBytesPerRow(pixels)
        let srcW = CVPixelBufferGetWidth(pixels)
        let srcH = CVPixelBufferGetHeight(pixels)
        let first = absorbed == 0
        let divisor = Float(absorbed + 1)
        let keep = law.keepFactor
        for y in 0 ..< size.height {
            for x in 0 ..< size.width {
                let (su, sv) = turn.sourcePoint(u: (Double(x) + 0.5) / Double(size.width),
                                                v: (Double(y) + 0.5) / Double(size.height))
                let sx = min(Int(su * Double(srcW)), srcW - 1)
                let sy = min(Int(sv * Double(srcH)), srcH - 1)
                let px = base + sy * stride + sx * 4
                let incoming: [Float] = [Float(px[2]) / 255, Float(px[1]) / 255, Float(px[0]) / 255]
                let i = (y * size.width + x) * 3
                for c in 0 ..< 3 {
                    let fresh = incoming[c]
                    let held = stack[i + c]
                    if first {
                        stack[i + c] = fresh
                    } else {
                        switch law {
                        case .mean: stack[i + c] = held + (fresh - held) / divisor
                        case .ember: stack[i + c] = max(held * keep, fresh)
                        case .brightest, .rearCurtain: stack[i + c] = max(held, fresh)
                        }
                    }
                    if law == .rearCurtain { latest[i + c] = fresh }
                }
            }
        }
        absorbed += 1
    }

    /// Wert eines Plattenpixels nach dem Zusammenfügen (vor der Kurve).
    private func composite(_ i: Int) -> Float {
        law == .rearCurtain ? curtainBlend(trail: stack[i], last: latest[i]) : stack[i]
    }

    public func linearRGB() throws -> [Float] {
        guard absorbed > 0 else { throw PlateTrouble.nothingAbsorbed }
        return (0 ..< stack.count).map(composite)
    }

    public func develop(_ curve: DevelopCurve, longEdge: Int?) throws -> CGImage {
        guard absorbed > 0 else { throw PlateTrouble.nothingAbsorbed }
        let out = longEdge.map { size.fitted(longEdge: $0) } ?? size
        var bytes = [UInt8](repeating: 255, count: out.pixelCount * 4)
        for oy in 0 ..< out.height {
            let y0 = oy * size.height / out.height
            let y1 = max(y0 + 1, (oy + 1) * size.height / out.height)
            let sy = max(1, (y1 - y0 + 3) / 4)
            for ox in 0 ..< out.width {
                let x0 = ox * size.width / out.width
                let x1 = max(x0 + 1, (ox + 1) * size.width / out.width)
                let sx = max(1, (x1 - x0 + 3) / 4)
                var sum: (Float, Float, Float) = (0, 0, 0)
                var n: Float = 0
                for y in Swift.stride(from: y0, to: y1, by: sy) {
                    for x in Swift.stride(from: x0, to: x1, by: sx) {
                        let i = (y * size.width + x) * 3
                        sum.0 += composite(i)
                        sum.1 += composite(i + 1)
                        sum.2 += composite(i + 2)
                        n += 1
                    }
                }
                let o = (oy * out.width + ox) * 4
                bytes[o] = UInt8((curve.apply(sum.0 / n) * 255).rounded())
                bytes[o + 1] = UInt8((curve.apply(sum.1 / n) * 255).rounded())
                bytes[o + 2] = UInt8((curve.apply(sum.2 / n) * 255).rounded())
            }
        }
        guard let image = ImageForge.image(rgba: bytes, size: out) else { throw PlateTrouble.allocation }
        return image
    }
}
