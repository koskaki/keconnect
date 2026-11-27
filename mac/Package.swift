// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Keconnect",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Keconnect", path: "Sources/Keconnect"),
        .executableTarget(name: "KeconnectSelfTest", path: "Sources/KeconnectSelfTest"),
    ]
)
