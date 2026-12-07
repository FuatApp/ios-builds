// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GebaerdeCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "GebaerdeCore", targets: ["GebaerdeCore"]),
    ],
    targets: [
        .target(
            name: "GebaerdeCore",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "GebaerdeCoreTests",
            dependencies: ["GebaerdeCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
