// swift-tools-version:5.10
// JarCore: Regeln von Skipjar ohne UI (Kalender, Runde, Ersparnis, Codes, Rangliste). Nur Foundation.
import PackageDescription

let package = Package(
    name: "JarCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "JarCore", targets: ["JarCore"])],
    targets: [.target(name: "JarCore", path: "Sources/JarCore")]
)
