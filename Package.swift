// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Watchpost",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Watchpost"),
        .testTarget(name: "WatchpostTests", dependencies: ["Watchpost"]),
    ]
)
