// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StudioKit",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v17) // Lib baut ab iOS 17; Apps können iOS 26 Features hinter Verfügbarkeitsprüfungen nutzen.
    ],
    products: [
        .library(name: "StudioKit", targets: ["StudioKit"])
    ],
    targets: [
        // Abo-Logik läuft über Apples StoreKit 2 (System-Framework) — keine externen Abhängigkeiten.
        .target(
            name: "StudioKit"
        ),
        .testTarget(
            name: "StudioKitTests",
            dependencies: ["StudioKit"]
        )
    ]
)
