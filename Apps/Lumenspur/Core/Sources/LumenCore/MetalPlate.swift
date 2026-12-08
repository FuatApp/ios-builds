import CoreGraphics
import CoreVideo
import Foundation
import Metal

/// Stapel auf der GPU. Der Shader wird zur Laufzeit aus Quelltext übersetzt (kein Metal-Toolchain-
/// Schritt im Build). Alle Puffer liegen im gemeinsamen Speicher, damit Gerät und Simulator gleich rechnen.
/// Stapel und letztes Bild sind `float4` je Pixel: der Mittelwert bleibt auch nach Stunden genau
/// (Float16 würde ab etwa 2.000 Bildern nicht mehr weiterzählen).
public final class MetalPlate: ExposurePlate {
    public let law: BlendLaw
    public let size: PlateSize
    public private(set) var absorbed = 0

    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let absorbPass: MTLComputePipelineState
    private let developPass: MTLComputePipelineState
    private let stack: MTLBuffer
    private let lastFrame: MTLBuffer
    private var inbox: MTLBuffer?

    public init(law: BlendLaw, size: PlateSize, device chosen: MTLDevice? = MTLCreateSystemDefaultDevice()) throws {
        guard let device = chosen, let queue = device.makeCommandQueue() else { throw PlateTrouble.noGPU }
        self.law = law
        self.size = size
        self.device = device
        self.queue = queue
        let library: MTLLibrary
        do {
            library = try device.makeLibrary(source: Self.kernels, options: nil)
        } catch {
            throw PlateTrouble.shaderBuild(error.localizedDescription)
        }
        guard let absorbFn = library.makeFunction(name: "lumen_absorb"),
              let developFn = library.makeFunction(name: "lumen_develop") else {
            throw PlateTrouble.shaderBuild("missing function")
        }
        absorbPass = try device.makeComputePipelineState(function: absorbFn)
        developPass = try device.makeComputePipelineState(function: developFn)
        let bytes = size.pixelCount * MemoryLayout<SIMD4<Float>>.stride
        let lastBytes = law == .rearCurtain ? bytes : MemoryLayout<SIMD4<Float>>.stride
        guard let stack = device.makeBuffer(length: bytes, options: .storageModeShared),
              let lastFrame = device.makeBuffer(length: lastBytes, options: .storageModeShared) else {
            throw PlateTrouble.allocation
        }
        self.stack = stack
        self.lastFrame = lastFrame
    }

    public func clear() { absorbed = 0 }

    public func absorb(_ pixels: CVPixelBuffer, turn: QuarterTurn) throws {
        let format = CVPixelBufferGetPixelFormatType(pixels)
        guard format == kCVPixelFormatType_32BGRA else { throw PlateTrouble.pixelFormat(format) }
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pixels) else { throw PlateTrouble.allocation }
        let stride = CVPixelBufferGetBytesPerRow(pixels)
        let rows = CVPixelBufferGetHeight(pixels)
        let width = CVPixelBufferGetWidth(pixels)
        let needed = stride * rows
        // Eingangspuffer wird wiederverwendet, solange die Bildgröße gleich bleibt.
        if inbox == nil || inbox!.length < needed {
            inbox = device.makeBuffer(length: needed, options: .storageModeShared)
        }
        guard let inbox else { throw PlateTrouble.allocation }
        memcpy(inbox.contents(), base, needed)

        var knobs = AbsorbKnobs(outW: UInt32(size.width), outH: UInt32(size.height), srcW: UInt32(width),
                                srcH: UInt32(rows), srcStride: UInt32(stride), turn: turn.rawValue,
                                law: law.kernelCode, count: UInt32(min(absorbed, Int(UInt32.max - 1))),
                                keep: law.keepFactor)
        try run(absorbPass) { encoder in
            encoder.setBuffer(inbox, offset: 0, index: 0)
            encoder.setBuffer(self.stack, offset: 0, index: 1)
            encoder.setBuffer(self.lastFrame, offset: 0, index: 2)
            encoder.setBytes(&knobs, length: MemoryLayout<AbsorbKnobs>.stride, index: 3)
            return (self.size.width, self.size.height)
        }
        absorbed += 1
    }

    public func linearRGB() throws -> [Float] {
        guard absorbed > 0 else { throw PlateTrouble.nothingAbsorbed }
        let count = size.pixelCount
        guard let target = device.makeBuffer(length: count * MemoryLayout<SIMD4<Float>>.stride,
                                             options: .storageModeShared) else { throw PlateTrouble.allocation }
        try developInto(target: target, out: size, curve: .neutral, wide: true)
        let floats = target.contents().bindMemory(to: Float.self, capacity: count * 4)
        var rgb = [Float](repeating: 0, count: count * 3)
        for i in 0 ..< count {
            rgb[i * 3] = floats[i * 4]
            rgb[i * 3 + 1] = floats[i * 4 + 1]
            rgb[i * 3 + 2] = floats[i * 4 + 2]
        }
        return rgb
    }

    public func develop(_ curve: DevelopCurve, longEdge: Int?) throws -> CGImage {
        guard absorbed > 0 else { throw PlateTrouble.nothingAbsorbed }
        let out = longEdge.map { size.fitted(longEdge: $0) } ?? size
        guard let target = device.makeBuffer(length: out.pixelCount * 4, options: .storageModeShared) else {
            throw PlateTrouble.allocation
        }
        try developInto(target: target, out: out, curve: curve, wide: false)
        let bytes = [UInt8](UnsafeBufferPointer(start: target.contents().bindMemory(to: UInt8.self,
                                                                                     capacity: out.pixelCount * 4),
                                                count: out.pixelCount * 4))
        guard let image = ImageForge.image(rgba: bytes, size: out) else { throw PlateTrouble.allocation }
        return image
    }

    private func developInto(target: MTLBuffer, out: PlateSize, curve: DevelopCurve, wide: Bool) throws {
        var look = DevelopKnobs(outW: UInt32(out.width), outH: UInt32(out.height), plateW: UInt32(size.width),
                                plateH: UInt32(size.height), law: law.kernelCode, gain: curve.gain,
                                blackPoint: curve.blackPoint, wide: wide ? 1 : 0)
        try run(developPass) { encoder in
            encoder.setBuffer(self.stack, offset: 0, index: 0)
            encoder.setBuffer(self.lastFrame, offset: 0, index: 1)
            encoder.setBuffer(target, offset: 0, index: 2)
            encoder.setBytes(&look, length: MemoryLayout<DevelopKnobs>.stride, index: 3)
            return (out.width, out.height)
        }
    }

    /// Ein Rechenschritt, synchron abgewartet (die Belichtung läuft ohnehin auf einer eigenen Queue).
    private func run(_ pass: MTLComputePipelineState,
                     _ bind: (MTLComputeCommandEncoder) -> (Int, Int)) throws {
        guard let commands = queue.makeCommandBuffer(), let encoder = commands.makeComputeCommandEncoder() else {
            throw PlateTrouble.gpuFault("encoder")
        }
        encoder.setComputePipelineState(pass)
        let (w, h) = bind(encoder)
        let side = 16
        let groups = MTLSize(width: (w + side - 1) / side, height: (h + side - 1) / side, depth: 1)
        encoder.dispatchThreadgroups(groups, threadsPerThreadgroup: MTLSize(width: side, height: side, depth: 1))
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        if let problem = commands.error { throw PlateTrouble.gpuFault(problem.localizedDescription) }
    }

    // Spiegeln die Strukturen im Shader (nur 4-Byte-Felder, gleiche Reihenfolge).
    private struct AbsorbKnobs {
        var outW: UInt32, outH: UInt32, srcW: UInt32, srcH: UInt32, srcStride: UInt32
        var turn: UInt32, law: UInt32, count: UInt32
        var keep: Float
    }

    private struct DevelopKnobs {
        var outW: UInt32, outH: UInt32, plateW: UInt32, plateH: UInt32, law: UInt32
        var gain: Float, blackPoint: Float
        var wide: UInt32
    }

    static let kernels = """
    #include <metal_stdlib>
    using namespace metal;

    struct AbsorbKnobs { uint outW; uint outH; uint srcW; uint srcH; uint srcStride; uint turn; uint law; uint count; float keep; };
    struct DevelopKnobs { uint outW; uint outH; uint plateW; uint plateH; uint law; float gain; float blackPoint; uint wide; };

    // Aufrechter Punkt -> Quellpixel (gleiche Regel wie QuarterTurn.sourcePoint).
    static float3 lumen_fetch(device const uchar *src, constant AbsorbKnobs &k, uint2 p) {
        float u = (float(p.x) + 0.5) / float(k.outW);
        float v = (float(p.y) + 0.5) / float(k.outH);
        float su = u; float sv = v;
        if (k.turn == 1) { su = v; sv = 1.0 - u; }
        else if (k.turn == 2) { su = 1.0 - u; sv = 1.0 - v; }
        else if (k.turn == 3) { su = 1.0 - v; sv = u; }
        uint sx = min(uint(su * float(k.srcW)), k.srcW - 1);
        uint sy = min(uint(sv * float(k.srcH)), k.srcH - 1);
        device const uchar *px = src + sy * k.srcStride + sx * 4;
        return float3(float(px[2]), float(px[1]), float(px[0])) / 255.0;
    }

    kernel void lumen_absorb(device const uchar *src [[buffer(0)]],
                             device float4 *stack [[buffer(1)]],
                             device float4 *last [[buffer(2)]],
                             constant AbsorbKnobs &k [[buffer(3)]],
                             uint2 gid [[thread_position_in_grid]]) {
        if (gid.x >= k.outW || gid.y >= k.outH) return;
        uint i = gid.y * k.outW + gid.x;
        float3 c = lumen_fetch(src, k, gid);
        float3 a = stack[i].rgb;
        float3 r = c;
        if (k.count > 0) {
            if (k.law == 1) { r = a + (c - a) / float(k.count + 1); }
            else if (k.law == 2) { r = max(a * k.keep, c); }
            else { r = max(a, c); }
        }
        stack[i] = float4(r, 1.0);
        if (k.law == 3) { last[i] = float4(c, 1.0); }
    }

    kernel void lumen_develop(device const float4 *stack [[buffer(0)]],
                              device const float4 *last [[buffer(1)]],
                              device uchar *target [[buffer(2)]],
                              constant DevelopKnobs &d [[buffer(3)]],
                              uint2 gid [[thread_position_in_grid]]) {
        if (gid.x >= d.outW || gid.y >= d.outH) return;
        uint x0 = gid.x * d.plateW / d.outW;
        uint x1 = max(x0 + 1, (gid.x + 1) * d.plateW / d.outW);
        uint y0 = gid.y * d.plateH / d.outH;
        uint y1 = max(y0 + 1, (gid.y + 1) * d.plateH / d.outH);
        uint sx = max(1u, (x1 - x0 + 3) / 4);
        uint sy = max(1u, (y1 - y0 + 3) / 4);
        float3 sum = float3(0.0);
        float n = 0.0;
        for (uint y = y0; y < y1; y += sy) {
            for (uint x = x0; x < x1; x += sx) {
                uint j = y * d.plateW + x;
                float3 v = stack[j].rgb;
                if (d.law == 3) {
                    float3 l = last[j].rgb;
                    v = 1.0 - (1.0 - l) * (1.0 - max(v - l, 0.0));
                }
                sum += v; n += 1.0;
            }
        }
        float3 v = sum / n;
        v = clamp((v - d.blackPoint) / max(1.0 - d.blackPoint, 0.0001) * d.gain, 0.0, 1.0);
        uint o = gid.y * d.outW + gid.x;
        if (d.wide == 1) {
            device float4 *wideOut = (device float4 *)target;
            wideOut[o] = float4(v, 1.0);
        } else {
            device uchar *px = target + o * 4;
            px[0] = uchar(rint(v.r * 255.0));
            px[1] = uchar(rint(v.g * 255.0));
            px[2] = uchar(rint(v.b * 255.0));
            px[3] = 255;
        }
    }
    """
}
