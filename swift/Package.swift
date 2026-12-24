// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "langbench",
    platforms: [.macOS(.v15)],  // UInt128 and Synchronization.Atomic
    targets: [
        // All the logic. The hot loops live in one module, so they are optimised together.
        .target(name: "LangBenchCore"),
        // The command line around it. The build label follows the SwiftPM configuration.
        .executableTarget(
            name: "langbench",
            dependencies: ["LangBenchCore"],
            swiftSettings: [.define("BUILD_LIGHT", .when(configuration: .release))]
        ),
        .testTarget(name: "LangBenchCoreTests", dependencies: ["LangBenchCore"]),
    ],
    swiftLanguageModes: [.v6]
)
