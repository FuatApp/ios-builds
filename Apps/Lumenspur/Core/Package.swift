// swift-tools-version: 5.9
import PackageDescription

// Belichtungs-Pipeline von Lumenspur: Bildquelle (Kamera oder Datei), Stapel (Metal/CPU),
// Entwicklungskurve, Clip „So entstand es“ und Ablage in „Fotos“. Keine Abhängigkeit zu anderen Apps.
let package = Package(
    name: "LumenCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "LumenCore", targets: ["LumenCore"])
    ],
    targets: [
        .target(name: "LumenCore")
    ]
)
