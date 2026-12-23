// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Watchpost",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "SearchSyntax"),
        .executableTarget(name: "Watchpost", dependencies: ["SearchSyntax"]),
        .executableTarget(
            name: "watchpost-mcp", dependencies: ["SearchSyntax"],
            path: "Sources/WatchpostMCP"),
        .testTarget(name: "WatchpostTests", dependencies: ["Watchpost", "SearchSyntax"]),
    ]
)
