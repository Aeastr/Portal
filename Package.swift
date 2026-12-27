// swift-tools-version:6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Portal",
    // The package can be imported by older apps; individual APIs declare availability.
    platforms: [.iOS(.v12), .macOS(.v10_15), .visionOS(.v2)],
    products: [
        .library(name: "Portal", targets: ["Portal"]),
    ],
    targets: [
        .target(name: "Portal"),
        .testTarget(
            name: "PortalTests",
            dependencies: ["Portal"]
        ),
    ]
)
