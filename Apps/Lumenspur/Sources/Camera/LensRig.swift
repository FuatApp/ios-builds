import AVFoundation
import CoreVideo
import Foundation

/// Die Rückkamera für Langzeitbelichtungen: BGRA-Bilder in Sensorlage, Bildstabilisierung aus, auf Wunsch
/// Belichtung, Fokus und Weißabgleich gesperrt. Bilder kommen auf der Warteschlange des PlateDesk an.
final class LensRig: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    enum Setup: Equatable { case ready, noCamera, denied, failed }

    let session = AVCaptureSession()
    /// Wird auf der PlateDesk-Warteschlange aufgerufen (Pixel, Zeitstempel in Sekunden).
    var onFrame: ((CVPixelBuffer, Double) -> Void)?
    private(set) var framesPerSecond: Double = 30

    private(set) var camera: AVCaptureDevice?
    /// Drehung, die die Verbindung selbst schon anwendet (gewollt 0: gedreht wird erst im Stapel).
    private(set) var deliveredAngle: Double = 0
    private let control = DispatchQueue(label: "de.appsjedewoche.lumenspur.lens")
    private let output = AVCaptureVideoDataOutput()

    static func askAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video)
        default: return false
        }
    }

    static var hasCamera: Bool {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
    }

    /// Richtet die Sitzung ein (1080p oder 4K, 30 oder 60 Bilder/s, soweit das Gerät es kann).
    func configure(uhd: Bool, sixty: Bool) async -> Setup {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            return .noCamera
        }
        guard await Self.askAccess() else { return .denied }
        return await withCheckedContinuation { (done: CheckedContinuation<Setup, Never>) in
            control.async {
                done.resume(returning: self.build(device: device, uhd: uhd, sixty: sixty))
            }
        }
    }

    private func build(device: AVCaptureDevice, uhd: Bool, sixty: Bool) -> Setup {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
        let preset: AVCaptureSession.Preset = uhd && session.canSetSessionPreset(.hd4K3840x2160) ? .hd4K3840x2160 : .hd1920x1080
        session.sessionPreset = session.canSetSessionPreset(preset) ? preset : .high
        guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { return .failed }
        session.addInput(input)
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: PlateDesk.shared.queue)
        guard session.canAddOutput(output) else { return .failed }
        session.addOutput(output)
        if let link = output.connection(with: .video) {
            // Keine Drehung an der Verbindung: Ein Wechsel mitten im Bilderstrom lieferte Bilder in zwei Lagen.
            if link.isVideoRotationAngleSupported(0) { link.videoRotationAngle = 0 }
            deliveredAngle = Double(link.videoRotationAngle)
            if link.isVideoStabilizationSupported { link.preferredVideoStabilizationMode = .off }
        }
        camera = device
        framesPerSecond = applyRate(sixty ? 60 : 30, to: device)
        return .ready
    }

    /// Setzt die Bildrate, wenn das aktive Format sie trägt; liefert die tatsächliche Rate.
    private func applyRate(_ wanted: Double, to device: AVCaptureDevice) -> Double {
        let supported = device.activeFormat.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= wanted }
        let rate = supported ? wanted : 30
        guard (try? device.lockForConfiguration()) != nil else { return 30 }
        device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: CMTimeScale(rate))
        device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: CMTimeScale(rate))
        device.unlockForConfiguration()
        return rate
    }

    func run() { control.async { if !self.session.isRunning { self.session.startRunning() } } }
    func halt() { control.async { if self.session.isRunning { self.session.stopRunning() } } }

    /// Sperrt Belichtung, Fokus und Weißabgleich auf die aktuellen Werte (vor dem Start).
    func freezeSettings() {
        control.async {
            guard let device = self.camera, (try? device.lockForConfiguration()) != nil else { return }
            if device.isExposureModeSupported(.locked) { device.exposureMode = .locked }
            if device.isFocusModeSupported(.locked) { device.focusMode = .locked }
            if device.isWhiteBalanceModeSupported(.locked) { device.whiteBalanceMode = .locked }
            device.unlockForConfiguration()
        }
    }

    /// Gibt die Sperren wieder frei (nach der Belichtung).
    func thawSettings() {
        control.async {
            guard let device = self.camera, (try? device.lockForConfiguration()) != nil else { return }
            if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                device.whiteBalanceMode = .continuousAutoWhiteBalance
            }
            device.unlockForConfiguration()
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        onFrame?(pixels, CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds)
    }
}
