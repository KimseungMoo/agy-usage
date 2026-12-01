// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AgyUsage",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "AgyUsageCore",
            targets: ["AgyUsageCore"]
        ),
        .executable(
            name: "AgyUsage",
            targets: ["AgyUsageApp"]
        ),
    ],
    targets: [
        .target(
            name: "AgyUsageCore",
            path: "Sources/AgyUsageCore"
        ),
        .executableTarget(
            name: "AgyUsageApp",
            dependencies: ["AgyUsageCore"],
            path: "Sources/AgyUsageApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
            ]
        ),
        .testTarget(
            name: "AgyUsageCoreTests",
            dependencies: ["AgyUsageCore"],
            path: "Tests/AgyUsageCoreTests"
        ),
    ]
)
