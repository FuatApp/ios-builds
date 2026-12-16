import SwiftUI
import UIKit

/// System-ShareSheet (UIActivityViewController) — der PDF-Export ist der EINZIGE
/// Weg nach draußen und immer nutzerinitiiert.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
