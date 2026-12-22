// swift-tools-version:6.2

import PackageDescription

let package = Package(
    name: "SharedSpaceCore",
    platforms: [
        .visionOS(.v26),
        .macOS(.v26)
    ],
    products: [
        .library(
            name: "SharedSpaceCore",
            targets: ["SharedSpaceCore"]
        )
    ],
    targets: [
        .target(
            name: "SharedSpaceCore",
            swiftSettings: [
                .enableUpcomingFeature("MemberImportVisibility")
            ]
        ),
        .testTarget(
            name: "SharedSpaceCoreTests",
            dependencies: ["SharedSpaceCore"],
            swiftSettings: [
                .enableUpcomingFeature("MemberImportVisibility")
            ]
        )
    ]
)
