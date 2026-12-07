import AVFoundation
import CoreGraphics
import Foundation
import SwiftUI
import UIKit
import Vision
import GebaerdeCore

/// Frontkamera + `VNDetectHumanHandPoseRequest`. Alles läuft auf dem Gerät; kein Bild wird
/// gespeichert oder gesendet. Die Bilder werden hochkant gedreht und gespiegelt, damit die
/// gezeichnete Hand zur Vorschau passt (die Merkmale selbst sind spiegelunabhängig).
@MainActor
final class CameraHandFeed: HandFeed {
    var onHand: ((TrackedHand?) -> Void)?
    var onUnavailable: (() -> Void)?

    private let session = AVCaptureSession()
    private let processor = HandFrameProcessor()
    private let sessionQueue = DispatchQueue(label: "de.appsjedewoche.fingra.session")
    private var configured = false

    var previewSession: AVCaptureSession? { session }

    init() {
        processor.deliver = { [weak self] hand in
            Task { @MainActor in self?.onHand?(hand) }
        }
    }

    func focus(alphabet: Alphabet, glyph: String) {}

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            run()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor in
                    if granted { self?.run() } else { self?.onUnavailable?() }
                }
            }
        default:
            onUnavailable?()
        }
    }

    func stop() {
        let session = self.session
        sessionQueue.async {
            if session.isRunning { session.stopRunning() }
        }
    }

    private func run() {
        if !configured {
            guard configure() else {
                onUnavailable?()
                return
            }
            configured = true
        }
        let session = self.session
        sessionQueue.async {
            if !session.isRunning { session.startRunning() }
        }
    }

    private func configure() -> Bool {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
        guard session.canAddInput(input) else { return false }
        session.addInput(input)

        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        output.setSampleBufferDelegate(processor, queue: processor.queue)
        guard session.canAddOutput(output) else { return false }
        session.addOutput(output)

        if let connection = output.connection(with: .video) {
            if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
        }
        return true
    }
}

/// Läuft auf der Kamera-Warteschlange: Vision-Anfrage je Bild, Ergebnis als `TrackedHand`.
final class HandFrameProcessor: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "de.appsjedewoche.fingra.vision", qos: .userInitiated)
    var deliver: (@Sendable (TrackedHand?) -> Void)?
    private let request: VNDetectHumanHandPoseRequest = {
        let r = VNDetectHumanHandPoseRequest()
        r.maximumHandCount = 1
        return r
    }()

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let size = CGSize(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
        let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up, options: [:])
        do {
            try handler.perform([request])
            guard let observation = request.results?.first else {
                deliver?(nil)
                return
            }
            let hand = try HandObservation(observation, imageSize: size)
            let normalized: [CGPoint] = try Joint.allCases.map { joint in
                let p = try observation.recognizedPoint(joint.visionName)
                return CGPoint(x: p.location.x, y: 1 - p.location.y)
            }
            deliver?(TrackedHand(observation: hand, normalized: normalized, imageSize: size))
        } catch {
            deliver?(nil)
        }
    }
}

/// Kameravorschau (gefüllt, Frontkamera wird vom System gespiegelt).
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        if let c = view.previewLayer.connection, c.isVideoRotationAngleSupported(90) {
            c.videoRotationAngle = 90
        }
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}
