// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SplitFlapCore",
    platforms: [.tvOS(.v17), .macOS(.v14)],
    products: [.library(name: "SplitFlapCore", targets: ["SplitFlapCore"])],
    targets: [
        .target(name: "SplitFlapCore"),
        // Mac tool that renders frames to PNG and times them. Not part of the app.
        .executableTarget(name: "snapshot", dependencies: ["SplitFlapCore"]),
        .testTarget(name: "SplitFlapCoreTests", dependencies: ["SplitFlapCore"]),
    ]
)
