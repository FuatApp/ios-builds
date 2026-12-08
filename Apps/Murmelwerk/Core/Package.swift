// swift-tools-version: 5.9
import PackageDescription

// MurmelCore: deterministische 2D-Physik, Teile, Level und Wertung für Murmelwerk. Nur Foundation.
let package = Package(
    name: "MurmelCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "MurmelCore", targets: ["MurmelCore"])
    ],
    targets: [
        .target(
            name: "MurmelCore",
            resources: [.copy("Resources/levels")]
        )
    ]
)
