// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Keconnect",
    platforms: [.macOS(.v13)],
    targets: [
        // Logika murni (parser) yang dipakai aplikasi dan dites oleh KeconnectSelfTest.
        .target(name: "KeconnectCore", path: "Sources/KeconnectCore"),
        .executableTarget(name: "Keconnect", dependencies: ["KeconnectCore"], path: "Sources/Keconnect"),
        .executableTarget(name: "KeconnectSelfTest", dependencies: ["KeconnectCore"], path: "Sources/KeconnectSelfTest"),
    ]
)
