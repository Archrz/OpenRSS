// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "OpenRSS",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "OpenRSS"),
        .testTarget(name: "OpenRSSTests", dependencies: ["OpenRSS"]),
    ]
)
