// swift-tools-version:5.10
// LotCore: das Rechenwerk von Tiefwort ohne UI (Lotung, Kante, Tageswörter, Wiederholung, Duell-Codes).
// Nur Foundation und Accelerate, damit App, Widget und Tests dieselben Regeln teilen.
import PackageDescription

let package = Package(
    name: "LotCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "LotCore", targets: ["LotCore"])],
    targets: [.target(name: "LotCore", path: "Sources/LotCore")]
)
