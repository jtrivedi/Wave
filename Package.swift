// swift-tools-version: 5.6

import PackageDescription

let package = Package(
    name: "Wave",
    platforms: [
        .iOS(.v13),
        .macOS(.v10_12)
    ],
    products: [
        .library(name: "Wave", targets: ["Wave"])
    ],
    targets: [
        .target(name: "Wave"),
        .testTarget(name: "WaveTests", dependencies: ["Wave"])
    ]
)
