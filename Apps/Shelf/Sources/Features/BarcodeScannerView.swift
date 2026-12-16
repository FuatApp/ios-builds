import SwiftUI
import VisionKit
import AVFoundation
import UIKit
import StudioKit

/// Barcode-Scanner (ISBN) via VisionKit DataScanner — komplett On-Device.
/// Gibt den erkannten Barcode-String zurück.
struct BarcodeScannerView: UIViewControllerRepresentable {
    /// Wird mit dem erkannten Code aufgerufen. Das Schließen des Sheets steuert der Aufrufer
    /// (setzt sein `isPresented` zurück) — robuster als ein im Coordinator gehaltenes `dismiss`.
    var onScan: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        try? scanner.startScanning()   // genau einmal beim Erstellen starten
        return scanner
    }

    func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let parent: BarcodeScannerView
        private var didScan = false
        init(_ parent: BarcodeScannerView) { self.parent = parent }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            handle(addedItems)
        }

        private func handle(_ items: [RecognizedItem]) {
            guard !didScan else { return }
            for item in items {
                if case let .barcode(barcode) = item, let payload = barcode.payloadStringValue {
                    didScan = true
                    Haptics.success()
                    parent.onScan(payload)
                    break
                }
            }
        }
    }
}

/// Hilfs-View: fragt zuerst die Kamera-Berechtigung an (sonst bleibt der Scanner beim ersten Start
/// für immer „nicht verfügbar"), zeigt dann den Scanner, einen Berechtigungs-Hinweis mit Link in die
/// Einstellungen, oder bei nicht unterstützten Geräten einen Hinweis. Immer mit Abbrechen-Button.
struct ScannerContainer: View {
    var onScan: (String) -> Void
    var onCancel: () -> Void

    @Environment(\.openURL) private var openURL
    @State private var cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)

    var body: some View {
        NavigationStack {
            content
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("common.cancel") { onCancel() }
                    }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch cameraStatus {
        case .authorized:
            // DataScanner ist nur verfügbar, WENN die Kamera freigegeben ist — daher erst hier prüfen.
            if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                BarcodeScannerView(onScan: onScan).ignoresSafeArea()
            } else {
                unsupported
            }
        case .notDetermined:
            // Erstkontakt: System-Dialog auslösen und auf die Antwort warten.
            ProgressView()
                .task {
                    let granted = await AVCaptureDevice.requestAccess(for: .video)
                    cameraStatus = granted ? .authorized : .denied
                }
        default: // .denied / .restricted
            denied
        }
    }

    private var unsupported: some View {
        ContentUnavailableView("scanner.unavailable.title",
                               systemImage: "barcode.viewfinder",
                               description: Text("scanner.unavailable.message"))
    }

    private var denied: some View {
        ContentUnavailableView {
            Label("scanner.denied.title", systemImage: "camera.fill")
        } description: {
            Text("scanner.denied.message")
        } actions: {
            Button("scanner.openSettings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        }
    }
}
