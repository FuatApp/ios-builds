import SwiftUI
import AVFoundation
import UIKit
import StudioKit

/// JPEG-Aufbereitung für Fang-Fotos in SwiftData `.externalStorage` (§4.1):
/// max. 1280 px lange Kante, Ziel ≤ 1 MB. Speichern schlägt nie an Fotogröße fehl (§14).
enum CatchPhoto {

    static func jpeg(from image: UIImage) -> Data? {
        let scaled = downscaled(image, maxDimension: 1280)
        // Kompression schrittweise senken, bis das Byte-Limit eingehalten ist.
        var quality: CGFloat = 0.8
        var data = scaled.jpegData(compressionQuality: quality)
        while let current = data, current.count > 1_000_000, quality > 0.3 {
            quality -= 0.1
            data = scaled.jpegData(compressionQuality: quality)
        }
        return data
    }

    private static func downscaled(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return image }
        let scale = maxDimension / longest
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}

/// System-Kamera als `UIViewControllerRepresentable` (bewusst KEIN eigener
/// AVFoundation-Sucher — simpel halten). Muster wie PetVault.
struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    var onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                Haptics.success()
                parent.onImage(image)
            } else {
                parent.onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onCancel()
        }
    }
}

/// Hülle um die Kamera: fragt zuerst die Berechtigung an, behandelt Denied/Restricted mit
/// Einstellungen-öffnen-Button + Alternative Fotomediathek (§7) und zeigt auf Geräten ohne
/// Kamera (Simulator) einen Hinweis statt zu crashen. Immer mit Abbrechen-Button.
struct CameraContainer: View {
    var onImage: (UIImage) -> Void
    var onPickFromLibrary: () -> Void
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
        if !UIImagePickerController.isSourceTypeAvailable(.camera) {
            // Simulator / Geräte ohne Kamera.
            ContentUnavailableView {
                Label("camera.unavailable.title", systemImage: "camera.fill")
            } description: {
                Text("camera.unavailable.message")
            } actions: {
                Button("camera.chooseLibrary") { onPickFromLibrary() }
            }
        } else {
            switch cameraStatus {
            case .authorized:
                CameraPicker(onImage: onImage, onCancel: onCancel)
                    .ignoresSafeArea()
            case .notDetermined:
                // Erstkontakt: System-Dialog auslösen und auf die Antwort warten.
                ProgressView()
                    .task {
                        let granted = await AVCaptureDevice.requestAccess(for: .video)
                        cameraStatus = granted ? .authorized : .denied
                    }
            default: // .denied / .restricted
                ContentUnavailableView {
                    Label("camera.denied.title", systemImage: "camera.fill")
                } description: {
                    Text("camera.denied")
                } actions: {
                    Button("camera.openSettings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    Button("camera.chooseLibrary") { onPickFromLibrary() }
                }
            }
        }
    }
}
