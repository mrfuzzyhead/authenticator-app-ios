// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "FuzzyAuth",
    platforms: [
        .iOS(.v26),
        .macOS(.v26)
    ],
    products: [
        .library(name: "FuzzyAuthCore", targets: ["FuzzyAuthCore"]),
        .executable(name: "FuzzyAuthApp", targets: ["FuzzyAuthApp"])
    ],
    targets: [
        .target(
            name: "FuzzyAuthCore",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .executableTarget(
            name: "FuzzyAuthApp",
            dependencies: ["FuzzyAuthCore"],
            resources: [.process("Resources/Assets.xcassets")],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "FuzzyAuthCoreTests",
            dependencies: ["FuzzyAuthCore"]
        ),
        .testTarget(
            name: "FuzzyAuthUITests",
            dependencies: ["FuzzyAuthCore"],
            path: "Tests/FuzzyAuthUITests"
        )
    ]
)
