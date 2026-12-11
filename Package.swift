// swift-tools-version:6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Portal",
    // The package can be imported by older apps; individual APIs declare availability.
    platforms: [.iOS(.v12), .macOS(.v10_15)],
    products: [
        .library(
            name: "Portal",
            targets: ["Portal"]),
        .library(
            name: "PortalTransitions",
            targets: ["PortalTransitions"]),
        .library(
            name: "PortalHeaders",
            targets: ["PortalHeaders"]),
    ],
    targets: [
        .target(name: "Portal"),
        .target(
            name: "PortalTransitions",
            dependencies: ["Portal"],
            path: "Sources/PortalTransitions"
        ),
        .target(
            name: "PortalHeaders",
            path: "Sources/PortalHeaders"
        ),
        .testTarget(
            name: "PortalHeadersTests",
            dependencies: ["PortalHeaders"],
            path: "Tests/PortalHeadersTests"
        ),
        .testTarget(
            name: "PortalTests",
            dependencies: ["Portal"]
        ),
    ]
)
