// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Tuck",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "TuckCore"),
        .executableTarget(name: "Tuck", dependencies: ["TuckCore"]),
        .testTarget(name: "TuckCoreTests", dependencies: ["TuckCore"]),
    ]
)
