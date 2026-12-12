// swift-tools-version:5.10
// Genauigkeitsprüfung der Lotung: simulierte Probanden laufen durch den echten App-Code (LotCore) auf den echten Bändern.
import PackageDescription

let package = Package(
    name: "lotprobe",
    platforms: [.macOS(.v14)],
    dependencies: [.package(name: "LotCore", path: "../../Apps/Tiefwort/Core")],
    targets: [.executableTarget(name: "lotprobe", dependencies: ["LotCore"])]
)
