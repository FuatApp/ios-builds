// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KrempelCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "KrempelCore", targets: ["KrempelCore"])
    ],
    targets: [
        .target(
            name: "KrempelCore",
            resources: [.process("Resources")]
        )
    ],
    swiftLanguageModes: [.v6]
)
