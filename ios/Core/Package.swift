// swift-tools-version:5.9
import PackageDescription

// Rules, schedules and plans with no UI. Foundation only, so the tests also run on Linux.
let package = Package(
    name: "MorningCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "MorningCore", targets: ["MorningCore"])],
    targets: [
        .target(name: "MorningCore"),
        .testTarget(name: "MorningCoreTests", dependencies: ["MorningCore"]),
    ]
)
