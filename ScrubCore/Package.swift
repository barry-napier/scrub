// swift-tools-version: 6.0
// Scrub's scanning, safety and cleaning logic, with no UI.
// Kept as a package so `swift test` runs the safety tests in seconds.
import PackageDescription

let package = Package(
    name: "ScrubCore",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "ScrubCore", targets: ["ScrubCore"]),
    ],
    targets: [
        .target(name: "ScrubCore"),
        .testTarget(name: "ScrubCoreTests", dependencies: ["ScrubCore"]),
    ]
)
